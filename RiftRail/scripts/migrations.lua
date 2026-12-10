-- migrations.lua
-- Rift Rail - 数据迁移任务集中管理
-- 功能：处理模组版本更新时的存档数据结构升级
-- 说明：本文件由 on_configuration_changed 调用，每次配置变更时运行
--       具体迁移任务通过内部条件判断确保"只在需要时执行"

local Migrations = {}

-- ============================================================================
-- 依赖注入
-- ============================================================================
local State, LTN, Util, Builder
function Migrations.init(deps)
    State   = deps.State
    LTN     = deps.LTN
    Util    = deps.Util
    Builder = deps.Builder
end

-- ============================================================================
-- [迁移任务 1] v0.1 -> v0.2: 构建 id_map 缓存
-- ============================================================================
-- 目的：为旧存档补充 custom_id -> unit_number 的快速查找表
-- 触发条件：storage.rift_rails 非空，但 id_map 为空
function Migrations.build_id_map()
    if storage.rift_rails and next(storage.rift_rails) ~= nil and next(storage.rift_rail_id_map) == nil then
        log("[Migration] 检测到旧存档，正在构建 id_map 缓存...")
        for unit_number, portaldata in pairs(storage.rift_rails) do
            storage.rift_rail_id_map[portaldata.id] = unit_number
        end
    end
end

-- ============================================================================
-- [迁移任务 2] v0.2 -> v0.3: 修复 children 列表结构
-- ============================================================================
-- 目的：为子实体列表补充相对坐标信息，支持克隆/传送功能
-- 触发条件：检测到 children[1] 是裸实体对象（而非 table）
function Migrations.fix_children_relative_pos()
    if storage.rift_rails then
        for _, portaldata in pairs(storage.rift_rails) do
            -- 判断是否为需要修复的旧数据：检查第一个 child 是否是实体对象，而不是 table
            if portaldata.children and #portaldata.children > 0 and portaldata.children[1].valid then
                log("[Migration] 正在修复建筑 ID " .. portaldata.id .. " 的 children 列表...")
                local new_children = {}
                if portaldata.shell and portaldata.shell.valid then
                    local center_pos = portaldata.shell.position
                    for _, child_entity in pairs(portaldata.children) do
                        if child_entity and child_entity.valid then
                            table.insert(new_children, {
                                entity = child_entity,
                                relative_pos = {
                                    x = child_entity.position.x - center_pos.x,
                                    y = child_entity.position.y - center_pos.y,
                                },
                            })
                        end
                    end
                    portaldata.children = new_children
                end
            end
        end
    end
end

-- ============================================================================
-- [迁移任务 3] v0.3 -> v0.4: 键名重构
-- ============================================================================
-- 目的：将 carriage_ahead/behind 重命名为 exit_car/entry_car
-- 触发条件：检测到旧键名存在
function Migrations.rename_carriage_to_car()
    if storage.rift_rails then
        log("[Migration] 开始执行存储键名迁移 (carriage -> car)...")
        for _, portaldata in pairs(storage.rift_rails) do
            if portaldata.carriage_ahead and not portaldata.exit_car then
                portaldata.exit_car = portaldata.carriage_ahead
                portaldata.carriage_ahead = nil
            end

            -- 迁移 carriage_behind -> entry_car
            if portaldata.carriage_behind and not portaldata.entry_car then
                portaldata.entry_car = portaldata.carriage_behind
                portaldata.carriage_behind = nil
            end
        end
    end
end

-- ============================================================================
-- [迁移任务 4] v0.4 -> v0.5: 构建活跃传送列表
-- ============================================================================
-- 目的：为 GC 优化创建数组结构的活跃传送器列表
-- 触发条件：active_teleporter_list 不存在
function Migrations.build_active_teleporter_list()
    if not storage.active_teleporter_list then
        storage.active_teleporter_list = {}
        if storage.active_teleporters then
            for _, portaldata in pairs(storage.active_teleporters) do
                table.insert(storage.active_teleporter_list, portaldata)
            end
            table.sort(storage.active_teleporter_list, function(a, b)
                return a.unit_number < b.unit_number
            end)
        end
    end
end

-- ============================================================================
-- [迁移任务 5] LTN 旧版连接清理（一次性）
-- ============================================================================
-- 目的：清理旧版 LTN 远程调用留下的残留数据
-- 触发条件：标志位 storage.rift_rail_ltn_remote_purged 不存在
function Migrations.purge_ltn_legacy()
    if not storage.rift_rail_ltn_remote_purged then
        log("[Migration] 正在清理旧版 LTN 连接...")
        if LTN.purge_legacy_connections then
            LTN.purge_legacy_connections()
        end
        storage.rift_rail_ltn_remote_purged = true
    end
end

-- ============================================================================
-- [迁移任务 6] LTN 路由表系统填充（一次性）
-- ============================================================================
-- 目的：为新版 LTN 路由表系统初始化数据
-- 触发条件：标志位 storage.rift_rail_ltn_table_migrated 不存在
function Migrations.build_ltn_routing_table()
    if storage.rift_rail_ltn_table_migrated then
        return
    end

    -- 只有在真正安装并启用了 LTN 模组时，才执行全量重建并标记完成
    if script.active_mods["LogisticTrainNetwork"] then
        log("[Migration] 正在为 LTN 路由表系统填充数据并初始化连接...")
        if LTN and LTN.rebuild_routing_table_from_storage then
            LTN.rebuild_routing_table_from_storage()
        end
        storage.rift_rail_ltn_table_migrated = true
    end
end

-- ============================================================================
-- [迁移任务 7] v0.8.0 Cybersyn 架构重构
-- ============================================================================
-- 目的：清理旧版连接数据，为 SE 环境重建 Cybersyn 连接
-- 触发条件：storage.rift_rails 存在 且 Cybersyn 模组已安装

-- ============================================================================
-- [迁移任务 8] v0.9.0-v0.10.1 多对多架构统一迁移
-- ============================================================================
-- 目的：
--   1. v0.9.0: 出口 paired_to_id -> source_ids（多对一）
--   2. v0.10.0: 入口 paired_to_id -> target_ids（一对多）
--   3. v0.10.1: 在值结构中缓存 unit_number（性能优化）
--   4. 清理中立模式的旧配对数据
-- 触发条件：storage.rift_rails 存在
function Migrations.unified_multi_pairing()
    if storage.rift_rails then
        log("[Migration] 开始执行多对多架构统一迁移 (v0.9.0-v0.10.1)...")

        local neutral_paired_count = 0
        for _, portal in pairs(storage.rift_rails) do
            -- 中立模式旧配对清理
            if portal.mode == "neutral" and portal.paired_to_id then
                neutral_paired_count = neutral_paired_count + 1
                portal.paired_to_id = nil
            end

            -- ============================================================
            -- [Part 1] 处理出口：paired_to_id -> source_ids（v0.9.0 网格化架构）
            -- 旧逻辑：出口通过 paired_to_id 指向唯一的入口
            -- 新逻辑：出口通过 source_ids 记录所有来源，paired_to_id 应为 nil
            -- ============================================================
            if portal.mode == "exit" then
                -- 1. 结构初始化：确保所有出口都有 source_ids 表
                if not portal.source_ids then
                    portal.source_ids = {}
                end

                -- 2. 数据转换：将旧的单一配对转换为带缓存的来源列表
                if portal.paired_to_id then
                    local source = State.get_portaldata_by_id(portal.paired_to_id)
                    if source and source.shell and source.shell.valid then
                        -- 直接创建带缓存的完整结构（整合 v0.10.1）
                        portal.source_ids[portal.paired_to_id] = {
                            custom_id = portal.paired_to_id,
                            unit_number = source.shell.unit_number,
                        }
                        log("[Migration] 转换出口 ID " .. portal.id .. ": 旧配对(" .. portal.paired_to_id .. ") -> source_ids (带缓存)")
                    end

                    -- 清空出口的配对指针，标志着它正式转为多对一被动模式
                    portal.paired_to_id = nil
                end

                -- 3. 升级现有 source_ids 结构（v0.10.1 实体ID缓存）
                -- 处理已存在但格式为旧版的 source_ids（值为 true 或缺少 unit_number）
                for source_id, source_info in pairs(portal.source_ids) do
                    if source_info == true or (type(source_info) == "table" and not source_info.unit_number) then
                        local source = State.get_portaldata_by_id(source_id)
                        if source and source.shell and source.shell.valid then
                            portal.source_ids[source_id] = {
                                custom_id = source_id,
                                unit_number = source.shell.unit_number,
                            }
                            log("[Migration] 出口 ID " .. portal.id .. " 升级 source_ids[" .. source_id .. "] 为缓存结构")
                        end
                    end
                end
            end

            -- ============================================================
            -- [Part 2] 处理入口：paired_to_id -> target_ids（v0.10.0 一对多架构）
            -- 旧逻辑：入口通过 paired_to_id 指向唯一的出口
            -- 新逻辑：入口通过 target_ids 可以指向多个出口
            -- ============================================================
            if portal.mode == "entry" then
                -- 1. 结构初始化：确保所有入口都有 target_ids 表
                if not portal.target_ids then
                    portal.target_ids = {}
                end

                -- 2. 数据转换：将旧的单一配对转换为带缓存的目标列表
                if portal.paired_to_id then
                    local target = State.get_portaldata_by_id(portal.paired_to_id)
                    if target and target.shell and target.shell.valid then
                        -- 直接创建带缓存的完整结构（整合 v0.10.1）
                        portal.target_ids[portal.paired_to_id] = {
                            custom_id = portal.paired_to_id,
                            unit_number = target.shell.unit_number,
                        }
                        log("[Migration] 转换入口 ID " .. portal.id .. ": 旧配对(" .. portal.paired_to_id .. ") -> target_ids (带缓存)")
                    end

                    -- 清空旧字段，完成数据结构升级
                    portal.paired_to_id = nil
                end

                -- 3. 升级现有 target_ids 结构（v0.10.1 实体ID缓存）
                -- 处理已存在但格式为旧版的 target_ids（值为 true 或缺少 unit_number）
                for target_id, target_info in pairs(portal.target_ids) do
                    if target_info == true or (type(target_info) == "table" and not target_info.unit_number) then
                        local target = State.get_portaldata_by_id(target_id)
                        if target and target.shell and target.shell.valid then
                            portal.target_ids[target_id] = {
                                custom_id = target_id,
                                unit_number = target.shell.unit_number,
                            }
                            log("[Migration] 入口 ID " .. portal.id .. " 升级 target_ids[" .. target_id .. "] 为缓存结构")
                        end
                    end
                end
            end
        end

        if neutral_paired_count > 0 then
            log("[Migration] 清理中立配对: " .. neutral_paired_count .. " 个")
            game.print({ "messages.rift-rail-migration-neutral-pairs-cleared", neutral_paired_count })
        end
        log("[Migration] 多对多架构统一迁移完成。")
    end
end

-- ============================================================================
-- [迁移任务 9] v0.10.0 物流连接重置（历史任务：已合并至任务 6 build_ltn_routing_table 统一执行）
-- ============================================================================

-- ============================================================================
-- [迁移任务 10 - 最终] 永久移除 Cybersyn 数据
-- ============================================================================
-- 目的：在彻底移除兼容模块前，最后一次清理所有写入 Cybersyn 的数据。
-- 触发条件：全局标志位 acks.rift_rail_cybersyn_fully_purged 不存在。
function Migrations.final_cybersyn_purge()
    -- 1. 使用全局标志位，确保此函数在每个存档中只运行一次
    if storage.rift_rail_cybersyn_fully_purged then
        return
    end

    -- 2. 检查 Cybersyn 是否存在，如果不存在则无需清理
    if not (remote.interfaces["cybersyn"] and storage.rift_rails) then
        -- 即使 Cybersyn 不存在，也设置标志位，避免下次重复检查
        storage.rift_rail_cybersyn_fully_purged = true
        return
    end

    log("[Migration] 开始执行最终的 Cybersyn 数据清理...")

    -- 3. [核心逻辑] 从 cybersyn_compat.lua 复制过来的清理代码

    -- 辅助函数：从 portaldata 中获取车站实体
    local function get_station(portaldata)
        if portaldata.children then
            for _, child_data in pairs(portaldata.children) do
                local child = child_data.entity
                if child and child.valid and child.name == "rift-rail-station" then
                    return child
                end
            end
        end
        return nil
    end

    -- 辅助函数：生成用于 Cybersyn 查找的排序键
    local function sorted_pair_key(a, b)
        if a < b then
            return a .. "|" .. b
        else
            return b .. "|" .. a
        end
    end

    -- 开始清理
    local all_stations = {}
    for _, portal in pairs(storage.rift_rails) do
        local station = get_station(portal)
        if station and station.valid then
            table.insert(all_stations, station)
            -- 第一步：无条件清除 se_elevators (单体伪装数据)
            remote.call("cybersyn", "write_global", nil, "se_elevators", station.unit_number)
        end
    end

    -- 第二步：暴力遍历所有两两组合，清除 connected_surfaces (连接数据)
    for i = 1, #all_stations do
        for j = i + 1, #all_stations do
            local s1 = all_stations[i]
            local s2 = all_stations[j]

            local s1_idx = s1.surface.index
            local s2_idx = s2.surface.index
            local k_surf = sorted_pair_key(s1_idx, s2_idx)
            local k_ent = sorted_pair_key(s1.unit_number, s2.unit_number)

            -- 发送删除指令
            remote.call("cybersyn", "write_global", nil, "connected_surfaces", k_surf, k_ent)
        end
    end

    log("[Migration] Cybersyn 最终清理完成。")
    game.print({ "messages.rift-rail-cybersyn-purged-success" })

    -- 4. [关键] 设置标志位，防止此函数再次运行
    storage.rift_rail_cybersyn_fully_purged = true
end

-- ============================================================================
-- [迁移任务 11] v0.10.0-v0.10.1 绝对坐标缓存生成
-- ============================================================================

-- 为所有现存建筑生成绝对坐标缓存
function Migrations.calculate_teleport_cache()
    if not storage.rift_rail_teleport_cache_calculated then
        if storage.rift_rails then
            for _, portaldata in pairs(storage.rift_rails) do
                if portaldata.shell and portaldata.shell.valid then
                    if not portaldata.cached_check_area then
                        local spawn_pos, check_area = Builder.compute_portal_geometry(portaldata.shell.position, portaldata.shell.direction)
                        portaldata.cached_spawn_pos = spawn_pos
                        portaldata.cached_check_area = check_area
                    end
                end
            end
        end
    end
    storage.rift_rail_teleport_cache_calculated = true
end

-- ============================================================================
-- [迁移任务 12] v0.12.0 CS2 开关字段补齐
-- ============================================================================
-- 目的：为旧存档中的传送门数据补充 cs2_enabled 默认值
-- 触发条件：标志位 storage.rift_rail_cs2_toggle_migrated 不存在
function Migrations.patch_cs2_enabled_default()
    if storage.rift_rail_cs2_toggle_migrated then
        return
    end

    local patched_count = 0
    if storage.rift_rails then
        for _, portaldata in pairs(storage.rift_rails) do
            if portaldata.cs2_enabled == nil then
                portaldata.cs2_enabled = false
                patched_count = patched_count + 1
            end
        end
    end

    storage.rift_rail_cs2_toggle_migrated = true

    if patched_count > 0 then
        log("[Migration] 已为 " .. patched_count .. " 个旧传送门补齐 cs2_enabled=false")
    end
end

-- ============================================================================
-- [迁移任务 13] 历史遗留：全图碰撞器实体化重建
-- ============================================================================
-- 目的：为了适应引擎更新，将所有旧的无 ID 碰撞器替换为带 unit_number 的新碰撞器。
-- 触发条件：标志位 storage.collider_migration_done 不为 true
function Migrations.rebuild_legacy_colliders()
    if not storage.collider_migration_done then
        if Builder and Builder.rebuild_all_colliders then
            Builder.rebuild_all_colliders()
            log("[Migration] 已完成历史遗留的全图碰撞器实体化重建。")
        end
        storage.collider_migration_done = true
    end
end

-- ============================================================================
-- [迁移任务 14] v0.12.3 状态机重构
-- ============================================================================
-- 目的：为旧存档中的传送门数据转换状态机枚举
-- 触发条件：存在标志位未迁移的情况 (以 portaldata.state 为准)
function Migrations.state_machine_refactor()
    if storage.rift_rails then
        for _, portaldata in pairs(storage.rift_rails) do
            if portaldata.state == nil then
                if portaldata.collider_needs_rebuild then
                    portaldata.state = 3 -- Teleport.STATE.REBUILDING
                elseif portaldata.is_teleporting then
                    portaldata.state = 2 -- Teleport.STATE.TELEPORTING
                elseif portaldata.waiting_car then
                    portaldata.state = 1 -- Teleport.STATE.QUEUED
                else
                    portaldata.state = 0 -- Teleport.STATE.DORMANT
                end

                -- 清理旧字段以节省内存
                portaldata.collider_needs_rebuild = nil
                portaldata.is_teleporting = nil
                -- waiting_car 不能删，因为它保存了列车实体的引用
            end
        end
        log("[Migration] 已完成传送门状态机数据的转换。")
    end
end

-- ============================================================================
-- [迁移任务 12] v0.13.13 销毁追踪 registration_number 显式映射重建
-- ============================================================================
function Migrations.rebuild_destroy_tracking_v3()
    if storage.rift_rails and not storage.destroy_tracking_v3_migrated then
        log("[Migration] 正在重建 v3 销毁追踪映射...")
        storage.destroy_registrations = {}
        storage.portal_destroy_registrations = {}
        for _, portaldata in pairs(storage.rift_rails) do
            if portaldata.shell and portaldata.shell.valid then
                local registration_number = script.register_on_object_destroyed(portaldata.shell)
                storage.destroy_registrations[registration_number] = {
                    portal_unit_number = portaldata.unit_number,
                    portal_id = portaldata.id,
                    entity_unit_number = portaldata.shell.unit_number,
                    entity_name = portaldata.shell.name,
                    role = "shell",
                    fatal = true,
                }
                storage.portal_destroy_registrations[portaldata.unit_number] = storage.portal_destroy_registrations[portaldata.unit_number] or {}
                storage.portal_destroy_registrations[portaldata.unit_number][registration_number] = true
            end
            if portaldata.children then
                for _, child_data in pairs(portaldata.children) do
                    if child_data.entity and child_data.entity.valid then
                        -- 补齐 unit_number
                        child_data.unit_number = child_data.entity.unit_number
                        -- 为旧档非碰撞器子实体补打钢印
                        if child_data.entity.name ~= "rift-rail-collider" then
                            local registration_number = script.register_on_object_destroyed(child_data.entity)
                            storage.destroy_registrations[registration_number] = {
                                portal_unit_number = portaldata.unit_number,
                                portal_id = portaldata.id,
                                entity_unit_number = child_data.entity.unit_number,
                                entity_name = child_data.entity.name,
                                role = child_data.entity.name,
                                fatal = true,
                            }
                            storage.portal_destroy_registrations[portaldata.unit_number] = storage.portal_destroy_registrations[portaldata.unit_number] or {}
                            storage.portal_destroy_registrations[portaldata.unit_number][registration_number] = true
                        end
                    end
                end
            end
        end
        storage.destroy_tracking_v3_migrated = true
        log("[Migration] v3 销毁追踪映射重建完成。")
    end
end

-- ============================================================================
-- [迁移任务 N] v0.13.3: 为旧存档的 portaldata 补全 stats 子表
-- ============================================================================
function Migrations.add_portal_stats()
    if storage.portal_stats_migrated then return end
    if not storage.rift_rails then return end
    for _, portaldata in pairs(storage.rift_rails) do
        if not portaldata.stats then
            portaldata.stats = {
                trains_sent        = 0,
                trains_received    = 0,
                creation_tick      = game.tick,
                last_sent_tick     = nil,
                last_received_tick = nil,
                ltn_sent           = 0,
                ltn_received       = 0,
                cs2_sent           = 0,
                cs2_received       = 0,
            }
        else
            if portaldata.stats.ltn_sent == nil then portaldata.stats.ltn_sent = 0 end
            if portaldata.stats.ltn_received == nil then portaldata.stats.ltn_received = 0 end
            if portaldata.stats.cs2_sent == nil then portaldata.stats.cs2_sent = 0 end
            if portaldata.stats.cs2_received == nil then portaldata.stats.cs2_received = 0 end
        end
    end
    storage.portal_stats_migrated = true
end

-- ============================================================================
-- 传送会话设置缓存迁移
-- ============================================================================
--- 为升级前已锁定出口的传送会话补齐设置缓存。
function Migrations.migrate_active_teleport_settings()
    for _, entry_portal in ipairs(storage.active_teleporter_list or {}) do
        if entry_portal and entry_portal.locked_exit_unit_number then
            entry_portal.placement_interval = entry_portal.placement_interval or settings.global["rift-rail-placement-interval"].value

            local exit_portal = State.get_portaldata_by_unit_number(entry_portal.locked_exit_unit_number)
            if exit_portal then
                exit_portal.cached_teleport_speed = exit_portal.cached_teleport_speed or settings.global["rift-rail-teleport-speed"].value
            end
        end
    end
end

-- ============================================================================
-- 默认出口迁移
-- ============================================================================
local function is_valid_default_exit(entry_portal, target_id)
    if not (target_id and entry_portal.target_ids and entry_portal.target_ids[target_id]) then
        return false
    end

    local target = State.get_portaldata_by_id(target_id)
    return target ~= nil and target.mode == "exit" and target.shell ~= nil and target.shell.valid
end

--- 修复入口默认出口，使其指向当前仍有效的已配对出口。
function Migrations.migrate_default_exits()
    for _, portaldata in pairs(storage.rift_rails or {}) do
        if portaldata.mode ~= "entry" then
            portaldata.default_exit_id = nil
        elseif not is_valid_default_exit(portaldata, portaldata.default_exit_id) then
            local next_default_id = nil
            for target_id in pairs(portaldata.target_ids or {}) do
                if is_valid_default_exit(portaldata, target_id) and (not next_default_id or target_id < next_default_id) then
                    next_default_id = target_id
                end
            end
            portaldata.default_exit_id = next_default_id
        end
    end
end

-- ============================================================================
-- CS2 拓扑重新计算迁移
-- ============================================================================
-- 目的：CS2 重构拓扑插件 API 后，在配置更新时触发拓扑重新计算并重置历史旧节点拓扑指针
-- 触发条件：标志位 storage.rift_rail_cs2_retopologized_v1 为 false，且 Cybersyn 2 已安装
function Migrations.retopologize_cs2()
    if storage.rift_rail_cs2_retopologized_v1 then
        return
    end

    -- 强制清除历史残留的旧拓扑缓存 ID，确保老存档升级时向 CS2 申请全新的拓扑对象
    storage.rift_rail_cs2_topology_id = nil

    if script.active_mods["cybersyn2"] then
        log("[Migration] 正在擦除旧拓扑缓存并触发 CS2 拓扑全自动重新计算...")
        local ok = pcall(remote.call, "cybersyn2", "retopologize")
        if not ok then
            pcall(remote.call, "cybersyn2", "rebuild_train_topologies")
        end
    end

    storage.rift_rail_cs2_retopologized_v1 = true
end

-- ============================================================================
-- 主入口：按顺序执行所有迁移任务
-- ============================================================================
function Migrations.run_all()
    -- 基础结构迁移（v0.1-v0.5）
    Migrations.build_id_map()
    Migrations.fix_children_relative_pos()
    Migrations.rename_carriage_to_car()
    Migrations.build_active_teleporter_list()

    -- 多对多架构迁移（优先完成 target_ids/source_ids 数据升级）
    Migrations.unified_multi_pairing()

    -- 物流系统迁移（在多对多数据就绪后，且仅当 LTN 存在时单次重建）
    Migrations.purge_ltn_legacy()
    Migrations.build_ltn_routing_table()

    -- 其他
    Migrations.final_cybersyn_purge()
    Migrations.calculate_teleport_cache()
    Migrations.patch_cs2_enabled_default()
    Migrations.rebuild_legacy_colliders()
    Migrations.state_machine_refactor()
    Migrations.migrate_default_exits()
    Migrations.migrate_active_teleport_settings()
    Migrations.rebuild_destroy_tracking_v3()
    Migrations.add_portal_stats()
    Migrations.retopologize_cs2()
end

return Migrations
