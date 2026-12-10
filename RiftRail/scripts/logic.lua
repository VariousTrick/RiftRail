-- scripts/logic.lua v0.0.3
-- 功能：业务逻辑核心 (集成物理碰撞器管理)

local Logic = {}
---@type StateModule|nil
local State = nil
---@type GuiModule|nil
local GUI = nil
---@type LtnModule|nil
local LTN = nil
---@type table|nil
local CS2 = nil
local Notifier = require("scripts.notifier")
local Util = require("scripts.util")

-- ============================================================================
-- 配置与辅助函数
-- ============================================================================
-- WARNING: This value MUST be kept in sync with the one in scripts/gui.lua
-- 警告：此值必须与 scripts/gui.lua 中的值保持同步
local MAX_CONNECTIONS = 5 -- 在这里设置最大连接数上限

-- 计算一个表中的键值对数量 (比 # 更安全，因其能处理非连续索引)
local function count_connections(id_table)
    if not id_table then
        return 0
    end
    local count = 0
    for _ in pairs(id_table) do
        count = count + 1
    end
    return count
end

local function is_valid_exit_target(entry_data, target_id)
    if not (target_id and entry_data.target_ids and entry_data.target_ids[target_id]) then
        return false
    end

    local target = State.get_portaldata_by_id(target_id)
    return target ~= nil and target.mode == "exit" and target.shell ~= nil and target.shell.valid
end

local function reconcile_default_exit(entry_data)
    if entry_data.mode ~= "entry" then
        entry_data.default_exit_id = nil
        return
    end

    if is_valid_exit_target(entry_data, entry_data.default_exit_id) then
        return
    end

    local next_default_id = nil
    for target_id in pairs(entry_data.target_ids or {}) do
        if is_valid_exit_target(entry_data, target_id) and (not next_default_id or target_id < next_default_id) then
            next_default_id = target_id
        end
    end
    entry_data.default_exit_id = next_default_id
end

--- 记录一条入口到出口的配对关系。
--- 入口通过 target_ids 保存出口，出口通过 source_ids 保存入口。
---@param source PortalData 入口
---@param target PortalData 出口
local function set_pair_link(source, target)
    source.target_ids = source.target_ids or {}
    target.source_ids = target.source_ids or {}
    source.target_ids[target.id] = {
        custom_id = target.id,
        unit_number = target.shell.unit_number,
    }
    target.source_ids[source.id] = {
        custom_id = source.id,
        unit_number = source.shell.unit_number,
    }
end

--- 判断模式切换时能否保留并反转现有配对。
--- 仅处理入口改出口或出口改入口；要求双方各自只有这条连接，且两侧索引互相对应。
--- 条件不满足或任一实体失效时返回 nil，由调用方解除当前传送门的连接。
---@param portaldata PortalData 正在切换模式的传送门
---@param new_mode string 切换后的模式
---@return PortalData|nil entry 当前配对的入口
---@return PortalData|nil exit 当前配对的出口
local function get_single_reverse_pair(portaldata, new_mode)
    local entry
    local exit

    if portaldata.mode == "entry" and new_mode == "exit" then
        if count_connections(portaldata.target_ids) ~= 1 then
            return nil
        end

        local target_id = next(portaldata.target_ids)
        entry = portaldata
        exit = State.get_portaldata_by_id(target_id)
        if not (exit and exit.mode == "exit" and exit.source_ids
                and count_connections(exit.source_ids) == 1 and exit.source_ids[entry.id]) then
            return nil
        end
    elseif portaldata.mode == "exit" and new_mode == "entry" then
        if count_connections(portaldata.source_ids) ~= 1 then
            return nil
        end

        local source_id = next(portaldata.source_ids)
        entry = State.get_portaldata_by_id(source_id)
        exit = portaldata
        if not (entry and entry.mode == "entry" and entry.target_ids
                and count_connections(entry.target_ids) == 1 and entry.target_ids[exit.id]) then
            return nil
        end
    else
        return nil
    end

    if not (entry.shell and entry.shell.valid and exit.shell and exit.shell.valid) then
        return nil
    end

    return entry, exit
end

--- 将已验证的一对入口→出口改为出口→入口，并重建双方索引。
--- 同时清空旧方向索引和锁定记录，并为新的入口设置默认出口。
local function reverse_pair_roles(entry, exit)
    entry.mode = "exit"
    exit.mode = "entry"
    entry.target_ids = {}
    entry.source_ids = {}
    exit.target_ids = {}
    exit.source_ids = {}
    entry.paired_to_id = nil
    exit.paired_to_id = nil
    entry.locking_entry_id = nil
    exit.locking_entry_id = nil
    entry.default_exit_id = nil
    exit.default_exit_id = entry.id

    set_pair_link(exit, entry)
end

---@param deps LogicDeps
function Logic.init(deps)
    State    = deps.State
    GUI      = deps.GUI
    LTN      = deps.LTN
    CS2      = deps.CS2
    Notifier = deps.Notifier or Notifier
end

function Logic.can_teleport_player(player)
    if not player then
        return false
    end

    local permission = settings.global["rift-rail-player-teleport-permission"].value
    return permission == "all" or (permission == "admins" and player.admin)
end

-- ============================================================================
-- 辅助函数：广播刷新
-- ============================================================================
local function refresh_all_guis()
    for _, player in pairs(game.connected_players) do
        local opened = player.opened

        -- 情况 1: 如果 opened 是实体 (比如其他模组直接 opened 实体，或者是兼容旧版)
        if opened and opened.valid and opened.object_name == "LuaEntity" then
            ---@cast opened LuaEntity
            if State.get_portaldata(opened) then
                GUI.build_or_update(player, opened)
            end

            -- 情况 2: 如果 opened 是我们的 GUI Frame
        elseif opened and opened.valid and opened.object_name == "LuaGuiElement" and opened.name == "rift_rail_main_frame" then
            -- 从 tags 中获取 unit_number
            local unit_number = opened.tags.unit_number
            if unit_number then
                -- 查找对应的实体数据
                local portaldata = State.get_portaldata_by_unit_number(unit_number)
                if portaldata and portaldata.shell and portaldata.shell.valid then
                    -- 传入实体进行刷新
                    GUI.build_or_update(player, portaldata.shell)
                end
            end
        end
    end
end

-- ============================================================================
-- 辅助函数：检查连接数并在归零时自动关闭物流开关
-- ============================================================================
local function check_and_reset_logistics(portaldata)
    if not portaldata then
        return
    end

    local connection_count = 0
    if portaldata.mode == "entry" and portaldata.target_ids then
        for _ in pairs(portaldata.target_ids) do
            connection_count = connection_count + 1
        end
    elseif portaldata.mode == "exit" and portaldata.source_ids then
        for _ in pairs(portaldata.source_ids) do
            connection_count = connection_count + 1
        end
    end

    -- 如果连接数已清零，则强制关闭开关
    if connection_count == 0 then
        portaldata.cybersyn_enabled = false
        portaldata.cs2_enabled = false
        portaldata.ltn_enabled = false
    end
end

--- 根据当前模式解除此门的全部配对，并删除双方索引。
--- 保留伙伴模式和伙伴的其他连接，然后更新默认出口、物流开关及 LTN 连接。
local function disconnect_mode_connections(portaldata)
    local partner_ids = {}
    local linked_ids = {}

    -- 先复制当前侧的关系 ID，再逐项删除双方记录。
    if portaldata.mode == "entry" then
        for target_id in pairs(portaldata.target_ids or {}) do
            table.insert(linked_ids, target_id)
        end

        for _, target_id in ipairs(linked_ids) do
            local target = State.get_portaldata_by_id(target_id)
            if target then
                if target.source_ids then
                    target.source_ids[portaldata.id] = nil
                end
                if target.paired_to_id == portaldata.id then
                    target.paired_to_id = nil
                end
                partner_ids[target.id] = target
            end
            portaldata.target_ids[target_id] = nil
        end
    elseif portaldata.mode == "exit" then
        for source_id in pairs(portaldata.source_ids or {}) do
            table.insert(linked_ids, source_id)
        end

        for _, source_id in ipairs(linked_ids) do
            local source = State.get_portaldata_by_id(source_id)
            if source then
                if source.target_ids then
                    source.target_ids[portaldata.id] = nil
                end
                if source.paired_to_id == portaldata.id then
                    source.paired_to_id = nil
                end
                reconcile_default_exit(source)
                partner_ids[source.id] = source
            end
            portaldata.source_ids[source_id] = nil
        end
    end

    portaldata.paired_to_id = nil
    for _, partner in pairs(partner_ids) do
        check_and_reset_logistics(partner)
        if script.active_mods["LogisticTrainNetwork"] and LTN and LTN.update_connection then
            LTN.update_connection(portaldata, partner)
        end
    end
    check_and_reset_logistics(portaldata)
end

-- ============================================================================
-- 辅助函数：构建包含图标的富文本显示名称（通知展示用纯图标）
-- ============================================================================
local function build_display_name(portaldata)
    return Util.build_portal_display_name(portaldata, true)
end

-- 解析输入名称中的开头图标（仅识别图标白名单标签，避免吞掉 [color=...] 等排版标签）
local function apply_parsed_portal_name(portaldata, raw_str)
    local prefix, icon_type, icon_name, separator, plain_name = string.match(raw_str, "^(%s*)%[([%w%-]+)=([%w%-]+)%](%s*)(.*)")
    if icon_type and icon_name and Util.is_richtext_icon_type(icon_type) then
        portaldata.icon = (icon_name ~= "rift-rail-placer") and { type = icon_type, name = icon_name } or nil
        portaldata.prefix = prefix
        portaldata.name = (separator or "") .. (plain_name or "")
        return
    end

    local p_space = string.match(raw_str, "^(%s*)")
    portaldata.prefix = p_space
    portaldata.name = raw_str
    portaldata.icon = nil
end

-- ============================================================================
-- 辅助函数：根据当前模式强制刷新车站限制 (防止引擎自动同步或未初始化)
-- ============================================================================
function Logic.refresh_station_limit(portaldata)
    local entity = State.get_station(portaldata)
    if not entity then
        return
    end
    if portaldata.mode == "exit" then
        entity.trains_limit = 0
    else
        entity.trains_limit = nil
    end
end

-- ============================================================================
-- 物理状态管理 (精准定点清除版)
-- ============================================================================
-- 物理状态管理 (带 children 列表同步)
local function update_collider_state(portaldata)
    if not (portaldata and portaldata.shell and portaldata.shell.valid) then
        return
    end

    -- 1. 清理旧的碰撞器 (同时从字典销户)
    if portaldata.children then
        -- 使用倒序遍历，安全地在循环中移除元素
        for i = #portaldata.children, 1, -1 do
            local child_data = portaldata.children[i]
            if child_data and child_data.entity and child_data.entity.valid and child_data.entity.name == "rift-rail-collider" then
                -- 防止字典泄漏
                if child_data.entity.unit_number and storage.collider_to_portal then
                    storage.collider_to_portal[child_data.entity.unit_number] = nil
                end

                -- 从地图上销毁
                child_data.entity.destroy()
                -- 从 children 列表中移除
                table.remove(portaldata.children, i)
            end
        end
    end

    -- 2. 如果是 [入口] 或 [中立] 模式，则创建新的碰撞器并登记
    if portaldata.mode == "entry" or portaldata.mode == "neutral" then
        local surface = portaldata.shell.surface
        local center = portaldata.shell.position
        local direction = portaldata.shell.direction

        -- 计算碰撞器的精确相对坐标
        local relative_pos = { x = 0, y = -2 } -- 基准 (North)
        if direction == 4 then                 -- East
            relative_pos = { x = 2, y = 0 }
        elseif direction == 8 then             -- South
            relative_pos = { x = 0, y = 2 }
        elseif direction == 12 then            -- West
            relative_pos = { x = -2, y = 0 }
        end

        -- 计算绝对世界坐标
        local target_pos = { x = center.x + relative_pos.x, y = center.y + relative_pos.y }

        -- 创建新实体
        local new_collider = surface.create_entity({
            name = "rift-rail-collider",
            position = target_pos,
            force = portaldata.shell.force,
        })

        -- 将新创建的碰撞器登记到 children 列表中并注册 ID
        if new_collider then
            if new_collider.unit_number then
                storage.collider_to_portal[new_collider.unit_number] = portaldata.unit_number
            end

            if portaldata.children then
                table.insert(portaldata.children, {
                    entity = new_collider,
                    relative_pos = relative_pos,
                })
            end
        end
    end
end


-- ============================================================================
-- 1. 更新名称（支持 Ctrl 确认时安全同步时刻表与中断）
-- ============================================================================

local function replace_station_in_interrupts(interrupts, old_name, new_name)
    if not interrupts or #interrupts == 0 then
        return false
    end
    local changed = false
    for _, intr in ipairs(interrupts) do
        if intr.targets then
            for _, target in ipairs(intr.targets) do
                if target.station == old_name then
                    target.station = new_name
                    changed = true
                end
            end
        end
        if intr.conditions then
            for _, cond in ipairs(intr.conditions) do
                if cond.station == old_name then
                    cond.station = new_name
                    changed = true
                end
            end
        end
    end
    return changed
end

--- 当全图同阵营已无其他同名旧站时，同步更新所有引用旧站名的列车时刻表与中断
local function sync_schedules_on_rename(force, old_backer_name, new_backer_name)
    if not (force and old_backer_name and new_backer_name and old_backer_name ~= new_backer_name) then
        return
    end
    if not (game and game.train_manager) then
        return
    end

    local remaining = game.train_manager.get_train_stops({ station_name = old_backer_name, force = force })
    if remaining and #remaining > 0 then
        return
    end

    local synced_groups = {}
    for _, train in pairs(game.train_manager.get_trains({ force = force })) do
        if train.valid then
            local sched = train.get_schedule()
            local group = sched and sched.group
            if sched and not (group and synced_groups[group]) then
                local records = sched.get_records()
                local records_changed = false
                if records then
                    for _, rec in ipairs(records) do
                        if rec.station == old_backer_name then
                            rec.station = new_backer_name
                            records_changed = true
                        end
                    end
                    if records_changed then
                        sched.set_records(records)
                    end
                end

                local interrupts = sched.get_interrupts()
                if replace_station_in_interrupts(interrupts, old_backer_name, new_backer_name) then
                    sched.set_interrupts(interrupts)
                end

                if group then
                    synced_groups[group] = true
                end
            end
        end
    end
end

function Logic.update_name(player_index, portal_id, new_string, sync_schedules)
    local player = game.get_player(player_index)
    local my_data = State.get_portaldata_by_id(portal_id)
    if not (player and my_data) then
        return
    end

    local child = State.get_station(my_data)
    local old_backer_name = (child and child.valid) and child.backer_name or nil

    apply_parsed_portal_name(my_data, new_string)

    -- 3. 更新实体显示名称
    local final_backer_name = nil
    if child and child.valid then
        local master_icon = "[item=rift-rail-placer]"
        local user_icon_str = ""
        if my_data.icon then
            user_icon_str = "[" .. my_data.icon.type .. "=" .. my_data.icon.name .. "]"
        end
        final_backer_name = master_icon .. (my_data.prefix or "") .. user_icon_str .. my_data.name
        child.backer_name = final_backer_name
        if my_data.cached_real_station_name ~= nil then
            my_data.cached_real_station_name = final_backer_name
        end

        if my_data.ltn_enabled and LTN and LTN.update_station_name_in_routes then
            LTN.update_station_name_in_routes(my_data.unit_number, final_backer_name)
        end

        if sync_schedules then
            sync_schedules_on_rename(child.force, old_backer_name, final_backer_name)
        end
    end

    player.print({ "messages.rift-rail-mode-changed", build_display_name(my_data) })

    -- 改名后强制刷新限制，防止引擎因为名字变动而错误同步限制
    Logic.refresh_station_limit(my_data)
    refresh_all_guis()
end

-- ============================================================================
-- 2. 模式切换
-- ============================================================================
function Logic.set_mode(player_index, portal_id, mode, skip_sync)
    local player = nil
    if player_index then
        player = game.get_player(player_index)
    end

    local my_data = State.get_portaldata_by_id(portal_id)
    if not my_data then
        return
    end

    local old_mode = my_data.mode
    if old_mode == mode then
        return
    end

    -- 先检查是否满足单配对反转条件；其他情况按旧模式解除原连接。
    local entry, exit = get_single_reverse_pair(my_data, mode)
    local changed_portals = { { portal = my_data, old_mode = old_mode } }

    -- 单配对反转会同时改变双方模式，因此两端都需要刷新。
    if entry and exit then
        local partner = (entry == my_data) and exit or entry
        table.insert(changed_portals, { portal = partner, old_mode = partner.mode })
        reverse_pair_roles(entry, exit)
    else
        -- 多配对、索引不完整或切换为中立时，只解除当前传送门的连接。
        disconnect_mode_connections(my_data)
        my_data.mode = mode
        my_data.locking_entry_id = nil
    end

    -- 同步每个发生模式变化的传送门及其外部物流状态。
    for _, change in ipairs(changed_portals) do
        reconcile_default_exit(change.portal)

        if LTN and LTN.on_portal_mode_changed then
            LTN.on_portal_mode_changed(change.portal, change.old_mode)
        end

        update_collider_state(change.portal)
        Logic.refresh_station_limit(change.portal)
    end

    -- 消息提示
    if player then
        local msg_key = "gui.rift-rail-mode-" .. mode
        player.print({ msg_key })
    end

    refresh_all_guis()

    if CS2 and CS2.on_topology_changed then
        -- 配对方向或角色发生变化后，刷新 CS2 使用的拓扑缓存。
        CS2.on_topology_changed()
    end
end

-- ============================================================================
-- 3. 配对逻辑 (重构：单向连接 Entry -> Exit)
-- ============================================================================
function Logic.pair_portals(player_index, source_id, target_id)
    local player = game.get_player(player_index)
    local source = State.get_portaldata_by_id(source_id)
    local target = State.get_portaldata_by_id(target_id)

    if not (source and target) then
        return
    end

    -- 统一确定连接方向，后续只按“入口 source → 出口 target”写入关系。
    local final_source = source
    local final_target = target

    -- 双方中立时，发起者作为入口，目标作为出口。
    if source.mode == "neutral" and target.mode == "neutral" then
        final_source = source
        final_target = target

    -- 一方已有模式时，中立端采用相反角色。
    elseif source.mode == "neutral" or target.mode == "neutral" then
        local fixed = (source.mode ~= "neutral") and source or target
        local neutral = (source.mode == "neutral") and source or target

        if fixed.mode == "entry" then
            -- 已有入口保持为 source，中立端作为出口。
            final_source = fixed
            final_target = neutral
        elseif fixed.mode == "exit" then
            -- 已有出口保持为 target，中立端作为入口。
            final_source = neutral
            final_target = fixed
        end

    -- 双方已有模式时，只接受入口和出口的组合，并在需要时调整方向。
    else
        if source.mode == "entry" and target.mode == "exit" then
            final_source = source
            final_target = target
        elseif source.mode == "exit" and target.mode == "entry" then
            final_source = target
            final_target = source
        else
            -- 入口不能连接入口，出口也不能连接出口。
            player.print({ "messages.rift-rail-error-same-mode" })
            return
        end
    end

    -- 后续检查和写入统一使用入口 source 与出口 target。
    source = final_source
    target = final_target
    source_id = source.id
    target_id = target.id

    -- 先检查重复配对和双方各自的连接上限。
    if source.target_ids and source.target_ids[target_id] then
        player.print({ "messages.rift-rail-error-already-paired" })
        return
    end

    -- 检查入口(Source)是否满了
    if count_connections(source.target_ids) >= MAX_CONNECTIONS then
        local name = build_display_name(source)
        player.print({ "messages.rift-rail-error-limit-reached", name, MAX_CONNECTIONS })
        return
    end

    -- 检查出口(Target)是否满了
    if count_connections(target.source_ids) >= MAX_CONNECTIONS then
        local name = build_display_name(target)
        player.print({ "messages.rift-rail-error-limit-reached", name, MAX_CONNECTIONS })
        return
    end

    -- 1. 验证入口不能是出口模式。
    if source.mode == "exit" then
        player.print({ "messages.rift-rail-error-source-is-exit" })
        return
    end

    -- 2. 验证出口不能是入口模式。
    if target.mode == "entry" then
        player.print({ "messages.rift-rail-error-target-is-entry" })
        return
    end

    -- 3. 写入入口和出口两侧的配对索引。
    set_pair_link(source, target)

    -- 4. 配对记录写入后，再将原本中立的两端设为入口或出口。
    if source.mode == "neutral" then
        Logic.set_mode(player_index, source_id, "entry", true)
    end

    if target.mode == "neutral" then
        Logic.set_mode(player_index, target_id, "exit", true)
    end

    reconcile_default_exit(source)

    -- 5. 反馈消息
    local source_display = build_display_name(source)
    local target_display = build_display_name(target)
    player.print({ "messages.rift-rail-pair-success", source_display, target_display })

    -- 物流连接同步与通知：若双方原本均已开启物流，在建立配对时建立跨地表连通并发送通知（受设置管辖）
    if source.ltn_enabled and target.ltn_enabled then
        if script.active_mods["LogisticTrainNetwork"] and LTN and LTN.update_connection then
            LTN.update_connection(source, target)
        end
    end

    Notifier.notify_paired(player, source, target)

    refresh_all_guis()

    if CS2 and CS2.on_topology_changed then
        CS2.on_topology_changed()
    end
end

-- ============================================================================
-- 4. 解绑逻辑
-- ============================================================================
-- 这个函数现在主要由 GUI 的“踢出”按钮调用，并且只处理“入口”
function Logic.unpair_portals(player_index, portal_id)
    local player = nil
    if player_index then
        player = game.get_player(player_index)
    end
    local portal = State.get_portaldata_by_id(portal_id)

    if not portal then
        return
    end

    -- 将所有逻辑代理到 unpair_portals_specific
    if portal.mode == "entry" and portal.target_ids then
        -- 遍历所有目标并逐个断开
        for target_id, _ in pairs(portal.target_ids) do
            Logic.unpair_portals_specific(player_index, portal.id, target_id)
        end
    elseif portal.mode == "exit" and portal.source_ids then
        -- 遍历所有来源并逐个断开
        for source_id, _ in pairs(portal.source_ids) do
            Logic.unpair_portals_specific(player_index, source_id, portal.id)
        end
    end

    -- refresh_all_guis() 已经包含在 _specific 函数中，这里无需重复调用
end

-- ============================================================================
-- 5. 远程观察
-- ============================================================================
function Logic.open_remote_view_by_target(player_index, target_id)
    local player = game.get_player(player_index)
    if not (player and target_id) then
        return
    end

    -- 直接使用传入的目标ID查找目标建筑
    local target = State.get_portaldata_by_id(target_id)
    if target and target.shell and target.shell.valid then
        player.opened = nil
        player.set_controller({
            type = defines.controllers.remote,
            position = target.shell.position,
            surface = target.shell.surface,
            zoom = player.zoom,
        })
    end
end

-- ============================================================================
-- 7. LTN 开关控制
-- ==========================================================================
function Logic.set_ltn_enabled(player_index, portal_id, enabled)
    local player = game.get_player(player_index)
    local my_data = State.get_portaldata_by_id(portal_id)
    if not (player and my_data) then
        return
    end

    -- 1. 只修改自己的开关状态
    my_data.ltn_enabled = enabled

    -- 2. 收集所有与自己有连接关系的伙伴
    local partners = {}
    if my_data.target_ids then
        for target_id, _ in pairs(my_data.target_ids) do
            local p = State.get_portaldata_by_id(target_id)
            if p then
                table.insert(partners, p)
            end
        end
    end
    if my_data.source_ids then
        for source_id, _ in pairs(my_data.source_ids) do
            local p = State.get_portaldata_by_id(source_id)
            if p then
                table.insert(partners, p)
            end
        end
    end

    -- 3. 遍历所有伙伴，通知兼容模块去重新评估连接状态
    for _, partner_data in ipairs(partners) do
        if LTN and LTN.update_connection then
            LTN.update_connection(my_data, partner_data)
        end
    end

    -- 4. 统一发送聚合汇总通知
    Notifier.notify_logistics_toggle(player, my_data, "LTN", enabled)

    refresh_all_guis()
end

-- ============================================================================
-- 7.1 CS2 开关控制
-- ============================================================================
function Logic.set_cs2_enabled(player_index, portal_id, enabled)
    local player = game.get_player(player_index)
    local my_data = State.get_portaldata_by_id(portal_id)
    if not (player and my_data) then
        return
    end

    my_data.cs2_enabled = enabled
    refresh_all_guis()

    local one_way_pairs = {}

    if CS2 and CS2.on_portal_cs2_toggle then
        -- 仅增量刷新与当前 portal 相关的缓存桶/抽屉，避免全表重建。
        CS2.on_portal_cs2_toggle(my_data.id)

        -- 仅提醒“单向可达”场景：A->B 可达，但 B->A 不可达。
        if CS2.get_one_way_pairs_for_portal then
            one_way_pairs = CS2.get_one_way_pairs_for_portal(my_data.id)
        end
    elseif CS2 and CS2.on_topology_changed then
        -- 兼容兜底：旧实现无增量接口时仍走全量重建。
        CS2.on_topology_changed()
    end

    -- 统一发送 CS2 聚合汇总通知与单向告警
    Notifier.notify_logistics_toggle(player, my_data, "Cybersyn", enabled)
    Notifier.notify_cs2_one_way(player, one_way_pairs)
end

-- ============================================================================
-- 8. 传送玩家逻辑
-- ============================================================================
function Logic.teleport_player(player_index, portal_id)
    local player = game.get_player(player_index)
    local portaldata = State.get_portaldata_by_id(portal_id)
    if not (player and portaldata) then
        return
    end
    if not Logic.can_teleport_player(player) then
        player.print({ "messages.rift-rail-player-teleport-disabled" })
        return
    end
    if player and portaldata and portaldata.shell and portaldata.shell.valid then
        -- 计算落点：位于建筑 "口子" 外面一点的位置，防止卡住
        -- 建筑中心到口子是 6 格，我们传送在 8 格的位置
        local dir = portaldata.shell.direction
        local offset = { x = 0, y = 0 }

        if dir == 0 then      -- North (开口在下) -> 传送到上方
            offset = { x = 0, y = -8 }
        elseif dir == 4 then  -- East (开口在左) -> 传送到右方
            offset = { x = 8, y = 0 }
        elseif dir == 8 then  -- South (开口在上) -> 传送到下方
            offset = { x = 0, y = 8 }
        elseif dir == 12 then -- West (开口在右) -> 传送到左方
            offset = { x = -8, y = 0 }
        end

        local target_pos = {
            x = portaldata.shell.position.x + offset.x,
            y = portaldata.shell.position.y + offset.y,
        }

        -- 尝试寻找附近的无碰撞位置 (防止传送到树或石头里)
        ---@type LuaSurface
        local surface = portaldata.shell.surface
        local safe_pos = surface.find_non_colliding_position("character", target_pos, 5, 1)
        if not safe_pos then
            safe_pos = target_pos
        end -- 如果找不到，强行传送

        -- 执行传送
        player.teleport(safe_pos, surface)

        -- 强制查找并销毁 GUI，不再依赖事件监听
        if player.gui.screen.rift_rail_main_frame then
            player.gui.screen.rift_rail_main_frame.destroy()
        end

        -- 清空 opened 状态，确保逻辑闭环
        player.opened = nil
    else
        if player then
            player.print({ "messages.rift-rail-error-self-invalid" })
        end
    end
end

-- ============================================================================
-- 9. 一键断开所有来源
-- ============================================================================
function Logic.unpair_all_from_exit(player_index, portal_id)
    local player = game.get_player(player_index)
    local portal = State.get_portaldata_by_id(portal_id)
    if not (player and portal and portal.mode == "exit") then
        return
    end

    if portal.source_ids and next(portal.source_ids) then
        local count = 0
        -- 创建一个源ID的临时副本进行遍历，因为 unpair_portals 会修改原始表
        local source_ids_copy = {}
        for id, _ in pairs(portal.source_ids) do
            table.insert(source_ids_copy, id)
        end

        for _, src_id in ipairs(source_ids_copy) do
            -- 调用现有的单体解绑逻辑，它会处理所有清理工作
            Logic.unpair_portals(player_index, src_id)
            count = count + 1
        end

        player.print({ "messages.rift-rail-unpair-all-success", count })
    end
end

-- ============================================================================
-- 10.精准解绑逻辑 (断开指定的一对连接)
-- ============================================================================
function Logic.unpair_portals_specific(player_index, source_id, target_id)
    local player = nil
    if player_index then
        player = game.get_player(player_index)
    end

    local source = State.get_portaldata_by_id(source_id)
    local target = State.get_portaldata_by_id(target_id)

    if not (source and target) then
        return
    end

    -- 记录解绑前双方的物流有效连通状态
    local ltn_was_active = source.ltn_enabled == true and target.ltn_enabled == true
    local cs2_was_active = source.cs2_enabled == true and target.cs2_enabled == true

    -- 1. 清理源头 (Entry) 的记录
    if source.target_ids then
        source.target_ids[target_id] = nil
    end
    reconcile_default_exit(source)

    -- 2. 清理目标 (Exit) 的记录
    if target.source_ids then
        target.source_ids[source_id] = nil
    end

    -- 检查双方的连接数，如果归零则自动关闭开关
    check_and_reset_logistics(source)
    check_and_reset_logistics(target)

    -- LTN 清理逻辑
    -- script.active_mods 检查，只有在 LTN 模组实际启用时才尝试清理
    if script.active_mods["LogisticTrainNetwork"] and LTN and LTN.update_connection then
        LTN.update_connection(source, target)
    end

    -- 3. 反馈消息：基础断开消息始终打印给操作玩家（不受物流设置影响）
    if player then
        -- 复用现有的本地化字符串，提示已断开与某某的连接
        local target_display = build_display_name(target)
        player.print({ "messages.rift-rail-unpair-success", target_display })
    end

    -- 4. 物流断开通知：仅在双方原本开启了跨地表物流且形成有效连通时发送，严格受设置管辖
    Notifier.notify_unpaired(player, source, target, ltn_was_active, cs2_was_active)

    refresh_all_guis()

    if CS2 and CS2.on_topology_changed then
        CS2.on_topology_changed()
    end
end

-- ============================================================================
-- 11. 设置默认出口
-- ============================================================================
function Logic.set_default_exit(player_index, entry_unit_number, target_exit_id)
    local player = game.get_player(player_index)
    local entry_data = State.get_portaldata_by_unit_number(entry_unit_number)

    if not (player and entry_data) then
        return
    end

    -- 验证: 必须是入口，且目标ID必须在已连接列表中
    if entry_data.mode == "entry" and is_valid_exit_target(entry_data, target_exit_id) then
        entry_data.default_exit_id = target_exit_id

        -- 获取目标名称用于提示
        local target_data = State.get_portaldata_by_id(target_exit_id)
        local target_name = target_data and build_display_name(target_data) or ("ID:" .. target_exit_id)

        player.print({ "", "[img=utility/status_working] ", { "gui.rift-rail-default-set", target_name } })

        -- 刷新界面 (更新星星状态和列表显示)
        refresh_all_guis()
    end
end

-- ============================================================================
-- 12.车站改名事件 (从 control.lua 迁移)
-- ============================================================================
function Logic.on_entity_renamed(event)
    local entity = event.entity
    if not (entity and entity.valid and entity.name == "rift-rail-station") then
        return
    end

    local portaldata = State.get_portaldata(entity)
    if not portaldata then
        return
    end

    local master_icon = "[item=rift-rail-placer]"
    local raw_name = entity.backer_name or ""
    local clean_str = raw_name:gsub("%[item=rift%-rail%-placer%]", "", 1)

    apply_parsed_portal_name(portaldata, clean_str)

    local user_icon_str = ""
    if portaldata.icon then
        user_icon_str = "[" .. portaldata.icon.type .. "=" .. portaldata.icon.name .. "]"
    end

    local final_backer_name = master_icon .. (portaldata.prefix or "") .. user_icon_str .. portaldata.name
    entity.backer_name = final_backer_name
    if portaldata.cached_real_station_name ~= nil then
        portaldata.cached_real_station_name = final_backer_name
    end

    -- 强制刷新列车限制，修正引擎因改名可能产生的自动同步错误
    Logic.refresh_station_limit(portaldata)

    -- 更新 LTN 路由表中的车站名缓存
    if portaldata.ltn_enabled and LTN.update_station_name_in_routes then
        LTN.update_station_name_in_routes(portaldata.unit_number, final_backer_name)
    end

    if portaldata.shell and portaldata.shell.valid then
        for _, player in pairs(game.connected_players) do
            local frame = player.gui.screen.rift_rail_main_frame
            if frame and frame.valid and frame.tags.unit_number == portaldata.unit_number then
                GUI.build_or_update(player, portaldata.shell)
            end
        end
    end
end

-- ============================================================================
-- 传送门配对拓扑查询与本地化输出
-- ============================================================================

-- 查询指定传送门配对的所有入口与出口信息 (返回纯数据结构，ID居首位)
function Logic.get_paired_portals(portal_or_id)
    local portal = nil

    if type(portal_or_id) == "number" then
        portal = State.get_portaldata_by_id(portal_or_id)
    elseif type(portal_or_id) == "string" then
        local id = tonumber(portal_or_id)
        portal = State.get_portaldata_by_id(id or portal_or_id)
    elseif type(portal_or_id) == "table" and (portal_or_id.id or portal_or_id.unit_number) then
        -- 传入的本身即为 portaldata 数据表
        portal = (portal_or_id.unit_number and State.get_portaldata_by_unit_number(portal_or_id.unit_number))
            or (portal_or_id.id and State.get_portaldata_by_id(portal_or_id.id))
            or portal_or_id
    else
        local target_entity = portal_or_id or (game and game.player and game.player.selected)
        portal = State.get_portaldata(target_entity)
    end

    if not portal then
        return nil
    end

    local function summarize(p)
        return {
            id = p.id,
            mode = p.mode,
            gps = Notifier.get_portal_gps(p),
            name = p.name or "",
            display_name = build_display_name(p),
        }
    end

    local exits = {}
    for tid in pairs(portal.target_ids or {}) do
        local p = State.get_portaldata_by_id(tid)
        if p then
            table.insert(exits, summarize(p))
        end
    end
    table.sort(exits, function(a, b) return a.id < b.id end)

    local entries = {}
    for sid in pairs(portal.source_ids or {}) do
        local p = State.get_portaldata_by_id(sid)
        if p then
            table.insert(entries, summarize(p))
        end
    end
    table.sort(entries, function(a, b) return a.id < b.id end)

    return {
        id = portal.id,
        mode = portal.mode,
        gps = Notifier.get_portal_gps(portal),
        name = portal.name or "",
        display_name = build_display_name(portal),
        entries = entries,
        exits = exits,
    }
end

-- 打印指定传送门的配对信息至聊天框/控制台 (委派给 Notifier 处理消息组装与输出)
function Logic.print_paired_portals(portal_or_id, player)
    -- 智能适配 (player, portal_id) 或 (portal_id, player)
    if portal_or_id and type(portal_or_id) ~= "number" and type(portal_or_id) ~= "string" and portal_or_id.valid and type(portal_or_id.print) == "function" and player ~= nil then
        player, portal_or_id = portal_or_id, player
    end

    local data = Logic.get_paired_portals(portal_or_id)
    if Notifier and Notifier.print_paired_portals then
        Notifier.print_paired_portals(player, data)
    end
    return data
end

return Logic
