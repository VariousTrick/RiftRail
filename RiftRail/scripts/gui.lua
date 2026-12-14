-- scripts/gui.lua
-- 【Rift Rail - GUI 模块 v1.0 正式版】
-- 功能：基于 Container 的相对 GUI，实现完美的打开/关闭体验
-- 复刻自传送门 Mod 逻辑

local GUI = {}

function GUI.clear_preview_render(player_index)
    if not storage.rift_rail_preview_renders then
        return
    end

    local render_obj = storage.rift_rail_preview_renders[player_index]
    if render_obj then
        if type(render_obj) == "table" then
            for _, rid in pairs(render_obj) do
                if rid and rid.valid then
                    rid.destroy()
                end
            end
        elseif render_obj.valid then
            render_obj.destroy()
        end
        storage.rift_rail_preview_renders[player_index] = nil
    end
end

function GUI.draw_preview_render(player, shell)
    if not (shell and shell.valid) then
        return
    end

    GUI.clear_preview_render(player.index)

    -- 第一层：内圈（粗壮的高亮主锁定环）
    local rid_inner = rendering.draw_circle({
        color = { r = 0, g = 1, b = 1, a = 1 },
        radius = 3.5,
        width = 4,
        filled = false,
        target = shell,
        surface = shell.surface,
        players = { player },
        draw_on_ground = false,
    })

    -- 第二层：外圈（轻薄的辅助瞄准环，增加层次感和体积感）
    local rid_outer = rendering.draw_circle({
        color = { r = 0, g = 1, b = 1, a = 0.3 },
        radius = 4.0,
        width = 1,
        filled = false,
        target = shell,
        surface = shell.surface,
        players = { player },
        draw_on_ground = false,
    })

    storage.rift_rail_preview_renders[player.index] = { rid_inner, rid_outer }
end

---@type StateModule|nil
local State = nil

-- WARNING: This value MUST be kept in sync with the one in scripts/logic.lua
-- 警告：此值必须与 scripts/logic.lua 中的值保持同步
local MAX_CONNECTIONS = 5

---@type UtilModule|nil
local Util = nil
---@type LogicModule|nil
local Logic = nil

local MODE_STATS_CONFIG = {
    entry = {
        trains_label = "gui.rift-rail-stats-trains-sent",
        last_label = "gui.rift-rail-stats-last-sent",
        ltn_label = "gui.rift-rail-stats-ltn-sent",
        cs2_label = "gui.rift-rail-stats-cs2-sent",
        trains_key = "trains_sent",
        last_tick_key = "last_sent_tick",
        ltn_key = "ltn_sent",
        cs2_key = "cs2_sent",
    },
    exit = {
        trains_label = "gui.rift-rail-stats-trains-received",
        last_label = "gui.rift-rail-stats-last-received",
        ltn_label = "gui.rift-rail-stats-ltn-received",
        cs2_label = "gui.rift-rail-stats-cs2-received",
        trains_key = "trains_received",
        last_tick_key = "last_received_tick",
        ltn_key = "ltn_received",
        cs2_key = "cs2_received",
    },
}

---@param dependencies table
function GUI.init(dependencies)
    State = dependencies.State
    Util = dependencies.Util
    Logic = dependencies.Logic
end

-- =================================================================================
-- 辅助函数：递归查找子元素
-- =================================================================================
local function find_element_recursively(element, name, expected_type)
    if not (element and element.valid) then
        return nil
    end
    if element.name == name and (not expected_type or element.type == expected_type) then
        return element
    end
    if element.children then
        for _, child in pairs(element.children) do
            local found = find_element_recursively(child, name, expected_type)
            if found then
                return found
            end
        end
    end
    return nil
end

local function set_control_enabled(frame, names, enabled)
    for _, name in pairs(names) do
        local control = find_element_recursively(frame, name)
        if control then
            control.enabled = enabled
        end
    end
end
-- =================================================================================
-- 辅助视图函数
-- =================================================================================

-- 构建显示名称
function GUI.build_display_name_flow(parent_flow, my_data)
    parent_flow.clear()

    -- 1. 确定图标字符串 (如果有自定义用自定义，没有则用默认)
    local icon_str = "[item=rift-rail-placer]"
    if my_data.icon and my_data.icon.type and my_data.icon.name then
        icon_str = "[" .. my_data.icon.type .. "=" .. my_data.icon.name .. "]"
    end

    -- 2. 拼接: [图标] 名字 (ID: xx)
    local display_caption = icon_str .. my_data.name .. " (ID: " .. my_data.id .. ")"

    -- 3. 创建 Label（限制最大宽度并允许横向压缩，避免超长名称把改名按钮挤出左侧面板）
    local name_label = parent_flow.add({
        type = "label",
        caption = display_caption,
        tooltip = display_caption,
        style = "bold_label",
    })
    name_label.style.horizontally_squashable = true
    name_label.style.maximal_width = 240

    -- 4. 改名笔
    parent_flow.add({
        type = "sprite-button",
        name = "rift_rail_rename_button",
        sprite = "utility/rename_icon",
        tooltip = { "gui.rift-rail-rename-tooltip" },
        style = "mini_button_aligned_to_text_vertically_when_centered",
    })
end

-- 构建编辑名称
function GUI.build_edit_name_flow(parent_flow, my_data)
    parent_flow.clear()

    -- 1. 确定初始文本 (默认图标 + 名字)
    local current_icon_str = "[item=rift-rail-placer]"
    if my_data.icon and my_data.icon.type and my_data.icon.name then
        current_icon_str = "[" .. my_data.icon.type .. "=" .. my_data.icon.name .. "]"
    end

    local textfield = parent_flow.add({
        type = "textfield",
        name = "rift_rail_rename_textfield",
        text = current_icon_str .. my_data.name,
        tooltip = { "gui.rift-rail-confirm-rename-tooltip" },
        icon_selector = true,
        handler = "on_gui_confirmed",
    })
    textfield.style.width = 200
    textfield.focus()
    textfield.select_all()

    parent_flow.add({
        type = "sprite-button",
        name = "rift_rail_confirm_rename_button",
        sprite = "utility/check_mark",
        tooltip = { "gui.rift-rail-confirm-rename-tooltip" },
        style = "mini_button_aligned_to_text_vertically_when_centered",
    })
end

-- =================================================================================
-- 主界面构建
-- =================================================================================

function GUI.build_or_update(player, entity)
    if not (player and entity and entity.valid) then
        return
    end

    -- 1. 获取数据
    local my_data = State.get_portaldata(entity)
    if not my_data then
        return
    end

    -- 2. 初始化玩家设置
    if not storage.rift_rail_player_settings[player.index] then
        storage.rift_rail_player_settings[player.index] = { show_preview = true }
    end
    local player_settings = storage.rift_rail_player_settings[player.index]

    -- 统计当前连接数，用于决定初始视图模式
    local connection_count = 0
    if my_data.mode == "entry" then
        if my_data.target_ids then
            for _ in pairs(my_data.target_ids) do
                connection_count = connection_count + 1
            end
        end
    elseif my_data.mode == "exit" then
        if my_data.source_ids then
            for _ in pairs(my_data.source_ids) do
                connection_count = connection_count + 1
            end
        end
    end

    -- 每次重新构建或打开 GUI 时，先清空可能遗留的旧高亮锁
    GUI.clear_preview_render(player.index)

    -- 3. 创建/清理 GUI
    local gui = player.gui.screen

    -- 清理旧窗口 (防止重复打开)
    if gui.rift_rail_main_frame then
        gui.rift_rail_main_frame.destroy()
    end

    -- 动态标题栏 (逻辑修正：如果没有自定义图标，强制显示默认图标)

    -- 1. 预设默认图标
    local title_icon = "[item=rift-rail-placer]"

    -- 2. 如果有自定义图标，则覆盖默认图标
    if my_data.icon and my_data.icon.type and my_data.icon.name then
        title_icon = "[" .. my_data.icon.type .. "=" .. my_data.icon.name .. "]"
    end

    -- 3. 拼接最终标题: [图标] 名字 (ID: 123)

    -- 使用 Factorio 的本地化拼接语法 {"", A, B, C}
    -- 这里的 {"entity-name.rift-rail-core"} 会自动读取 locale 文件显示为 "裂隙铁路控制核心"
    local title_caption = {
        "",                            -- 空字符串开头，表示这是一个拼接列表
        title_icon,                    -- 图标字符串 "[item=...]"
        " ",                           -- 空格
        { "entity-name.rift-rail-core" },
        " (ID: " .. my_data.id .. ")", -- 后面拼接 ID
    }

    local frame = gui.add({
        type = "frame",
        name = "rift_rail_main_frame",
        direction = "vertical",
    })

    -- 让窗口自动居中
    frame.auto_center = true

    -- 存储 Unit Number，用于后续逻辑
    -- 同时保存 unit_number 和 view_mode
    frame.tags = { unit_number = my_data.unit_number }

    -- 欺骗引擎：告诉游戏“现在玩家打开的是这个窗口”
    -- 这会自动关闭原本的箱子界面！
    player.opened = frame

    -- 纯正原生系统标题栏 (Global Title Bar)
    local title_bar = frame.add({ type = "flow", name = "rift_rail_title_bar", direction = "horizontal" })

    -- 我们自己把总标题写进这个 header 里
    title_bar.add({
        type = "label",
        caption = title_caption,
        style = "frame_title",
        ignored_by_interaction = true,
    })

    -- 原生拖拽弹簧区
    local drag_space = title_bar.add({ type = "empty-widget", style = "draggable_space_header" })
    drag_space.style.horizontally_stretchable = true
    drag_space.style.minimal_height = 24
    drag_space.style.minimal_width = 24
    drag_space.drag_target = frame

    -- 绝对原生的关闭按钮
    title_bar.add({
        type = "sprite-button",
        name = "rift_rail_close_button",
        style = "frame_action_button",
        sprite = "utility/close",
    })

    -- 主体大框架
    local content_flow = frame.add({ type = "flow", direction = "horizontal" })
    content_flow.style.vertical_align = "top"

    -- 左侧深层容器底座 (The Left "坑")
    local left_inset = content_flow.add({ type = "frame", style = "inside_deep_frame" })
    left_inset.style.minimal_width = 300
    left_inset.style.maximal_width = 300

    local left_pane = left_inset.add({ type = "flow", direction = "vertical" })
    left_pane.style.padding = 8
    left_pane.style.horizontally_stretchable = true

    -- 4. 专属参数金属铭牌 (无缝贴边效果)
    -- 使用 subheader_frame 产生浅色金属凸起感
    local name_bg = left_pane.add({ type = "frame", style = "subheader_frame", name = "name_bg_frame" })

    -- 刚好抵消 left_pane 的 8 像素 padding，强行和顶/左/右边缘贴死
    name_bg.style.top_margin = -8
    name_bg.style.left_margin = -8
    name_bg.style.right_margin = -8
    name_bg.style.bottom_margin = 12 -- 底部留出间距，与下方的控件区隔开
    name_bg.style.horizontally_stretchable = true

    -- 给铭牌内部一点呼吸感
    name_bg.style.padding = 6
    name_bg.style.left_padding = 12

    -- 将原本的排版流装进这个铭牌底座里
    local name_flow = name_bg.add({ type = "flow", name = "name_flow", direction = "horizontal" })
    name_flow.style.vertical_align = "center"
    name_flow.style.horizontally_stretchable = true

    GUI.build_display_name_flow(name_flow, my_data)

    -- 5. 模式切换 (三态开关) 与专属工具栏
    local switch_state = "none"
    if my_data.mode == "entry" then
        switch_state = "left"
    end
    if my_data.mode == "exit" then
        switch_state = "right"
    end

    left_pane.add({ type = "label", caption = { "gui.rift-rail-mode-label" } })

    -- 创建一个水平流，把开关和右侧的快捷按钮包起来
    local mode_flow = left_pane.add({ type = "flow", direction = "horizontal" })
    mode_flow.style.vertical_align = "center"
    mode_flow.style.bottom_margin = 2
    mode_flow.style.horizontally_stretchable = true

    -- 左侧：原有的模式切换开关
    local mode_switch = mode_flow.add({
        type = "switch",
        name = "rift_rail_mode_switch",
        switch_state = switch_state,
        allow_none_state = true,
        left_label_caption = { "gui.rift-rail-mode-entry" },
        right_label_caption = { "gui.rift-rail-mode-exit" },
        tooltip = (switch_state == "left" and { "gui.rift-rail-mode-tooltip-left" }) or (switch_state == "right" and { "gui.rift-rail-mode-tooltip-right" }) or { "gui.rift-rail-mode-tooltip-none" },
    })
    mode_switch.style.bottom_margin = 12

    -- 中间：隐形弹簧，负责把后面的按钮死死推到最右侧
    local l_mode_pusher = mode_flow.add({ type = "empty-widget" })
    l_mode_pusher.style.horizontally_stretchable = true

    -- 快捷打印配对信息到聊天框按钮 (位于眼睛预览按钮左侧)
    local print_btn = mode_flow.add({
        type = "sprite-button",
        name = "rift_rail_print_info_button",
        sprite = "riftrail-chat-icon",
        tooltip = { "gui.rift-rail-btn-print-info-tooltip" },
        style = "tool_button",
    })
    print_btn.style.padding = 0

    -- 1. 读取当前预览状态
    local is_preview_on = (player_settings.show_preview == true)

    -- 2. 创建状态切换按钮
    local preview_btn = mode_flow.add({
        type = "sprite-button",
        name = "rift_rail_toggle_preview_button",
        sprite = is_preview_on and "riftrail-eye-closed-icon" or "riftrail-eye-open-icon",
        tooltip = { "gui.rift-rail-preview-checkbox" },
        style = "tool_button",
        -- auto_toggle = true, -- 开启按压开关模式
        -- toggled = is_preview_on, -- 根据状态决定是否高亮底色
    })
    preview_btn.style.padding = 0

    -- 仅在当前玩家有权限时显示手动传送按钮。
    if Logic.can_teleport_player(player) then
        local tp_btn = mode_flow.add({
            type = "sprite-button",
            name = "rift_rail_tp_player_button",
            sprite = "riftrail-teleport-player-icon",
            tooltip = { "gui.rift-rail-btn-player-teleport" },
            style = "tool_button",
        })
        tp_btn.style.padding = 0
    end

    -- 右侧弹簧
    local r_mode_pusher = mode_flow.add({ type = "empty-widget" })
    r_mode_pusher.style.width = 2

    -- 定义一个通用的启用状态变量
    local any_connection_exists = (connection_count > 0)

    -- 6. 连接状态
    left_pane.add({ type = "line", direction = "horizontal" })
    local status_flow = left_pane.add({ type = "flow", direction = "vertical" })
    status_flow.add({ type = "label", caption = { "gui.rift-rail-status-label" } })

    -- 重构连接状态显示
    -- 使用预计算的 count
    if my_data.mode == "entry" then
        if connection_count > 0 then
            status_flow.add({
                type = "label",
                caption = { "gui.rift-rail-status-connected-targets", connection_count },
                style = "bold_label",
            })
        else
            status_flow.add({ type = "label", caption = { "gui.rift-rail-status-unpaired" }, style = "bold_label" })
        end
    elseif my_data.mode == "exit" then
        if connection_count > 0 then
            status_flow.add({
                type = "label",
                caption = { "gui.rift-rail-status-connected-sources", connection_count },
                style = "bold_label",
            })
        else
            status_flow.add({ type = "label", caption = { "gui.rift-rail-status-unpaired" }, style = "bold_label" })
        end
    end
    status_flow.style.bottom_margin = 12

    -- 7. 连接控制
    left_pane.add({ type = "label", caption = { "gui.rift-rail-connections-label" } })

    -- 创建一个水平容器，用于并排显示下拉框和默认按钮
    local drop_flow = left_pane.add({ type = "flow", direction = "horizontal" })
    drop_flow.style.vertical_align = "center"

    local dropdown = drop_flow.add({ type = "drop-down", name = "rift_rail_target_dropdown" })
    local dropdown_items = {}
    local dropdown_ids = {}
    local dropdown_is_paired = {} -- true: 已连接, false: 未连接, nil: 分隔符
    local selected_idx = 1
    local all_portals = State.get_all_portaldatas()

    -- 1. 添加已连接的伙伴 (统一逻辑)
    local connected_map = {}
    if my_data.mode == "entry" then
        connected_map = my_data.target_ids or {}
    elseif my_data.mode == "exit" then
        connected_map = my_data.source_ids or {}
    end

    local ordered_ids = {}
    for id, _ in pairs(connected_map) do
        table.insert(ordered_ids, id)
    end
    table.sort(ordered_ids)

    for idx, id in ipairs(ordered_ids) do
        local p_data = State.get_portaldata_by_id(id)
        if p_data then
            local icon_str = (p_data.icon and p_data.icon.name) and ("[" .. p_data.icon.type .. "=" .. p_data.icon.name .. "] ") or ""
            local item_text = { "", "[", tostring(idx), "] ", icon_str, p_data.name, " (ID:", p_data.id, ") [", p_data.surface.name, "]" }
            if my_data.mode == "entry" and my_data.default_exit_id == id then
                item_text = { "", "[color=0.2, 0.8, 0.2]", item_text, "[/color]" }
            end
            table.insert(dropdown_items, item_text)
            table.insert(dropdown_ids, id)
            table.insert(dropdown_is_paired, true)
        end
    end

    -- 只有当自己还没满员时，才显示“未连接”列表
    local current_connection_count = #ordered_ids
    if current_connection_count < MAX_CONNECTIONS then
        -- 2. 添加分隔符 (仅当列表不为空时)
        if #ordered_ids > 0 then
            table.insert(dropdown_items, "──────────")
            table.insert(dropdown_ids, 0)
            table.insert(dropdown_is_paired, "separator")
        end

        -- 3. 添加未连接的伙伴 (统一逻辑)
        local existing_connections = connected_map
        for _, p_data in pairs(all_portals) do
            if p_data.id ~= my_data.id and not existing_connections[p_data.id] then
                -- 入口可以连接到 (出口 或 中立)
                local can_connect = (my_data.mode == "entry" and p_data.mode ~= "entry")
                    -- 出口可以连接到 (入口 或 中立)
                    or (my_data.mode == "exit" and p_data.mode ~= "exit")
                    -- 中立可以连接到任何
                    or (my_data.mode == "neutral")

                if can_connect then
                    -- 额外检查目标是否已满员
                    local target_connection_count = 0
                    if p_data.mode == "entry" and p_data.target_ids then
                        for _ in pairs(p_data.target_ids) do
                            target_connection_count = target_connection_count + 1
                        end
                    elseif p_data.mode == "exit" and p_data.source_ids then
                        for _ in pairs(p_data.source_ids) do
                            target_connection_count = target_connection_count + 1
                        end
                    end

                    if target_connection_count < MAX_CONNECTIONS then
                        -- 只有当目标也没满员时，才把它加到列表里
                        local icon_str = (p_data.icon and p_data.icon.name) and ("[" .. p_data.icon.type .. "=" .. p_data.icon.name .. "] ") or ""
                        table.insert(dropdown_items, { "", icon_str, p_data.name, " (ID:", p_data.id, ") [", p_data.surface.name, "]" })
                        table.insert(dropdown_ids, p_data.id)
                        table.insert(dropdown_is_paired, false)
                    end
                end
            end
        end
    end

    -- 如果之前有选中的目标，尝试在新的列表中找回它的序号
    if my_data.last_selected_source_id then
        for i, id in ipairs(dropdown_ids) do
            if id == my_data.last_selected_source_id then
                selected_idx = i
                break
            end
        end
    end

    dropdown.items = dropdown_items
    dropdown.tags = { ids = dropdown_ids, self_id = my_data.id, is_paired_map = dropdown_is_paired }

    if #dropdown_items > 0 then
        dropdown.selected_index = selected_idx
    end

    -- 默认设置全宽
    dropdown.style.width = 280
    -- 卫星按钮：设为默认 (仅在管理模式且为入口时显示)
    if my_data.mode == "entry" then
        -- 缩窄下拉框宽度，腾出空间给按钮
        dropdown.style.width = 248 -- 原280减去约32

        drop_flow.add({
            type = "sprite-button",
            name = "rift_rail_set_default_button",
            sprite = "utility/status_working",
            tooltip = { "gui.rift-rail-tooltip-set-default" },
            style = "tool_button",
            enabled = (#dropdown_items > 0),
        })
    end

    -- 统一的动态主操作按钮
    local btn_flow = left_pane.add({ type = "flow", direction = "horizontal" })
    btn_flow.style.top_margin = 4

    btn_flow.add({
        type = "button",
        name = "rift_rail_action_button",
        caption = "...",
        style = "red_button",
        enabled = (#dropdown_items > 0),
    })

    local station_exists = State.get_station(my_data) ~= nil

    btn_flow.add({
        type = "button",
        name = "rift_rail_open_station_button",
        caption = { "gui.rift-rail-btn-open-station" },
        enabled = station_exists,
    })
    left_pane.add({ type = "line", direction = "horizontal" })

    -- 8. CS2 开关 (仅在安装 cybersyn2 时显示)
    if script.active_mods["cybersyn2"] or script.active_mods["LogisticTrainNetwork"] then
        if script.active_mods["cybersyn2"] then
            local cs2_flow = left_pane.add({ type = "flow", direction = "horizontal" })
            cs2_flow.style.vertical_align = "center"
            cs2_flow.style.bottom_margin = 4

            local cs2_btn_enabled = any_connection_exists

            cs2_flow.add({
                type = "checkbox",
                name = "rift_rail_cs2_checkbox",
                state = my_data.cs2_enabled == true,
                caption = { "gui.rift-rail-cs2-checkbox" },
                tooltip = { "gui.rift-rail-cs2-tooltip" },
                enabled = cs2_btn_enabled,
            })
        end

        -- 9. LTN 开关 (适配多对一启用条件)
        if script.active_mods["LogisticTrainNetwork"] then
            -- 移除此处额外横向线，和 CS2 紧凑贴合
            local ltn_flow = left_pane.add({ type = "flow", direction = "horizontal" })
            ltn_flow.style.vertical_align = "center"
            ltn_flow.style.bottom_margin = 4

            -- LTN 开关启用条件
            local ltn_btn_enabled = any_connection_exists

            ltn_flow.add({
                type = "checkbox",
                name = "rift_rail_ltn_checkbox",
                state = my_data.ltn_enabled == true,
                caption = { "gui.rift-rail-ltn-checkbox" },
                tooltip = { "gui.rift-rail-ltn-tooltip" },
                enabled = ltn_btn_enabled,
            })
        end
        left_pane.add({ type = "line", direction = "horizontal" })
    end

    -- 10. 运行档案 (数据统计) 显示开关
    -- 统一预览逻辑：直接使用下拉框选中的目标
    -- dropdown_ids 和 selected_idx 是我们在上面构建列表时生成的局部变量
    local preview_target_id = nil
    if dropdown_ids and selected_idx and selected_idx > 0 then
        preview_target_id = dropdown_ids[selected_idx]
    end

    -- 容错：如果玩家设置里还没有这个字段，默认为 false (不显示)
    if player_settings.show_stats == nil then
        player_settings.show_stats = false
    end

    left_pane.add({
        type = "checkbox",
        name = "rift_rail_show_stats_check",
        state = player_settings.show_stats,
        caption = { "gui.rift-rail-stats-checkbox" },
    })

    -- 如果玩家勾选了"显示运行档案"，在复选框下方渲染统计面板
    if player_settings.show_stats and my_data.stats then
        local s = my_data.stats

        local service_ticks = game.tick - (s.creation_tick or game.tick)
        local service_str = Util.format_duration(service_ticks)

        local stats_frame = left_pane.add({ type = "frame", direction = "vertical", style = "inside_shallow_frame" })
        -- stats_frame.style.top_margin = 4
        stats_frame.style.padding = 6

        local stats_title = stats_frame.add({ type = "label", caption = { "gui.rift-rail-stats-title" }, style = "bold_label" })
        stats_title.style.bottom_margin = 4

        local function add_stat_row(parent, label_key, value)
            local row = parent.add({ type = "flow", direction = "horizontal" })
            row.add({ type = "label", caption = { label_key } })
            local spacer = row.add({ type = "empty-widget" })
            spacer.style.horizontally_stretchable = true
            row.add({ type = "label", caption = value, style = "bold_label" })
        end

        local function format_last_tick(last_tick)
            if not last_tick then
                return { "gui.rift-rail-stats-never" }
            end
            return { "gui.rift-rail-stats-last-sent-value", Util.format_duration(game.tick - last_tick) }
        end

        local function add_positive_stat(parent, label_key, value)
            if value and value > 0 then
                add_stat_row(parent, label_key, value)
            end
        end

        add_stat_row(stats_frame, "gui.rift-rail-stats-service-time", service_str)

        local cfg = MODE_STATS_CONFIG[my_data.mode]
        if cfg then
            add_stat_row(stats_frame, cfg.trains_label, s[cfg.trains_key])
            add_stat_row(stats_frame, cfg.last_label, format_last_tick(s[cfg.last_tick_key]))
            add_positive_stat(stats_frame, cfg.ltn_label, s[cfg.ltn_key])
            add_positive_stat(stats_frame, cfg.cs2_label, s[cfg.cs2_key])
        end
    end

    -- 11. 摄像头预览窗口 & 独立抽屉深入
    if preview_target_id and player_settings.show_preview then
        local partner = State.get_portaldata_by_id(preview_target_id)
        if partner and partner.shell and partner.shell.valid then
            -- 左右面板之间的间距
            local spacer_h = content_flow.add({ type = "empty-widget" })
            spacer_h.style.width = 8

            local right_column = content_flow.add({ type = "flow", direction = "vertical" })
            right_column.style.vertically_stretchable = true
            right_column.style.maximal_width = 300

            local is_paired = (dropdown_is_paired[selected_idx] == true)
            local partner_title = partner.name .. " [" .. partner.shell.surface.name .. "]"

            -- 上半部独立的标题按钮（限制最大宽度，避免超长名称横向撑大摄像头区域）
            local title_btn = right_column.add({
                type = "button",
                name = "rift_rail_remote_view_button",
                caption = partner_title,
                tooltip = is_paired and { "", partner_title, "\n", { "gui.rift-rail-btn-view" } } or partner_title,
                style = "list_box_item",
                enabled = is_paired,
            })
            title_btn.style.horizontally_stretchable = true
            title_btn.style.horizontally_squashable = true
            title_btn.style.maximal_width = 300
            title_btn.style.font = "default-bold"
            title_btn.style.horizontal_align = "center"
            title_btn.style.minimal_height = 28

            -- 高度设为和左边 spacer_h 的宽度一致(8)，就能形成极其工整的十字型底板缝隙
            local spacer_v = right_column.add({ type = "empty-widget" })
            spacer_v.style.height = 8

            -- 给摄像头单独挖一个深色坑
            local cam_inset = right_column.add({ type = "frame", style = "inside_deep_frame" })
            cam_inset.style.horizontally_stretchable = true
            cam_inset.style.vertically_stretchable = true
            cam_inset.style.padding = 0

            local cam = cam_inset.add({
                type = "camera",
                name = "rift_rail_preview_camera",
                position = partner.shell.position,
                surface_index = partner.shell.surface.index,
                zoom = 0.2,
            })
            cam.style.minimal_width = 300
            cam.style.minimal_height = 300
            cam.style.horizontally_stretchable = true
            cam.style.vertically_stretchable = true

            -- 在目标传送门外壳上打一个仅自己可见的全息高亮框
            GUI.draw_preview_render(player, partner.shell)
        end
    end

    -- 手动初始化按钮状态
    -- 强制触发一次选择状态更新，以设置按钮的初始外观
    local fake_event = {
        element = dropdown,
        player_index = player.index, -- 把当前玩家的 index 加到 fake_event 中
    }
    GUI.handle_selection_state_changed(fake_event, frame)
end

-- =================================================================================
-- 事件处理
-- =================================================================================

-- 点击事件上下文构建：统一做空值/有效性检查，避免每个处理器重复写防线
local function build_click_context(event)
    if not (event and event.element and event.element.valid) then
        return nil
    end

    local player = game.get_player(event.player_index)
    if not player then
        return nil
    end

    local frame = player.gui.screen.rift_rail_main_frame
    if not (frame and frame.valid) then
        return nil
    end

    return {
        event = event,
        player = player,
        frame = frame,
        el_name = event.element.name,
    }
end

-- 从主窗口标签中取出当前传送门数据（统一入口）
local function get_context_portaldata(ctx)
    local unit_number = ctx.frame.tags and ctx.frame.tags.unit_number
    if not unit_number then
        return nil
    end
    return State.get_portaldata_by_unit_number(unit_number)
end

-- 点击事件分发表：按按钮名路由处理，替代大段 if/elseif
local CLICK_HANDLERS = {}

-- 关闭按钮：直接销毁窗口
CLICK_HANDLERS["rift_rail_close_button"] = function(ctx)
    ctx.frame.destroy()
end

-- 主操作按钮：配对/断开连接
CLICK_HANDLERS["rift_rail_action_button"] = function(ctx)
    local my_data = get_context_portaldata(ctx)
    if not my_data then
        return
    end

    local dropdown = find_element_recursively(ctx.frame, "rift_rail_target_dropdown")
    if not (dropdown and dropdown.selected_index > 0) then
        return
    end

    local selected_index = dropdown.selected_index
    local is_paired_map = dropdown.tags.is_paired_map
    local target_id = dropdown.tags.ids[selected_index]
    local status = is_paired_map[selected_index]

    if not target_id or target_id == 0 or status == "separator" then
        return
    end

    if status == true then
        -- 断开连接：入口断出口，出口踢入口
        if my_data.mode == "entry" then
            remote.call("RiftRail", "unpair_portals_specific", ctx.player.index, my_data.id, target_id)
        else
            remote.call("RiftRail", "unpair_portals_specific", ctx.player.index, target_id, my_data.id)
        end
    else
        -- 配对连接：核心逻辑会自行判断 entry/exit 角色
        remote.call("RiftRail", "pair_portals", ctx.player.index, my_data.id, target_id)
    end
end

-- 打开车站界面：如果车站数据存在就打开，否则提示错误
CLICK_HANDLERS["rift_rail_open_station_button"] = function(ctx)
    local my_data = get_context_portaldata(ctx)
    if not my_data then
        return
    end

    local station = State.get_station(my_data)
    if station then
        ctx.player.opened = station
    else
        ctx.player.print({ "messages.rift-rail-error-station-missing" })
    end
end

-- 改名按钮：把显示用的 Label 替换成 Textfield，预填当前名字，自动聚焦并全选文本，准备接受输入
CLICK_HANDLERS["rift_rail_rename_button"] = function(ctx)
    local my_data = get_context_portaldata(ctx)
    if not my_data then
        return
    end

    local name_flow = find_element_recursively(ctx.frame, "name_flow")
    if name_flow then
        GUI.build_edit_name_flow(name_flow, my_data)
    end
end

-- 统一执行改名提交（供点击绿色对勾按钮与文本框回车复用）
local function confirm_rename(player, frame, sync_schedules)
    local unit_number = frame and frame.valid and frame.tags and frame.tags.unit_number
    if not unit_number then
        return
    end
    local my_data = State.get_portaldata_by_unit_number(unit_number)
    if not my_data then
        return
    end

    local textfield = find_element_recursively(frame, "rift_rail_rename_textfield")
    if textfield and textfield.valid then
        remote.call("RiftRail", "update_portal_name", player.index, my_data.id, textfield.text, sync_schedules == true)
    end
end

-- 确认改名按钮：提交新的传送门名称
CLICK_HANDLERS["rift_rail_confirm_rename_button"] = function(ctx)
    confirm_rename(ctx.player, ctx.frame, ctx.event and ctx.event.control == true)
end

-- 设置默认出口按钮：把当前下拉选择的目标设为默认出口 (仅入口可见)
CLICK_HANDLERS["rift_rail_set_default_button"] = function(ctx)
    local my_data = get_context_portaldata(ctx)
    if not my_data then
        return
    end

    -- 按钮与下拉是同级：从父容器直接抓取目标下拉
    local drop_flow = ctx.event.element.parent
    local dropdown = drop_flow and drop_flow["rift_rail_target_dropdown"]
    if dropdown and dropdown.selected_index > 0 and dropdown.tags and dropdown.tags.ids then
        local target_id = dropdown.tags.ids[dropdown.selected_index]
        if target_id then
            remote.call("RiftRail", "set_default_exit", ctx.player.index, my_data.unit_number, target_id)
        end
    end
end

-- 传送玩家按钮
CLICK_HANDLERS["rift_rail_tp_player_button"] = function(ctx)
    local my_data = get_context_portaldata(ctx)
    if not my_data then
        return
    end

    GUI.clear_preview_render(ctx.player.index)
    remote.call("RiftRail", "teleport_player", ctx.player.index, my_data.id)
end

-- 远程视角按钮
CLICK_HANDLERS["rift_rail_remote_view_button"] = function(ctx)
    -- 目标始终取当前下拉选择
    local dropdown = find_element_recursively(ctx.frame, "rift_rail_target_dropdown", "drop-down")
    local target_id = nil
    if dropdown and dropdown.selected_index > 0 and dropdown.tags and dropdown.tags.ids then
        target_id = dropdown.tags.ids[dropdown.selected_index]
    end

    if target_id then
        remote.call("RiftRail", "open_remote_view_by_target", ctx.player.index, target_id)
    end
end

-- 打印配对信息按钮：将当前传送门的所有配对信息输出到玩家聊天框
CLICK_HANDLERS["rift_rail_print_info_button"] = function(ctx)
    local my_data = get_context_portaldata(ctx)
    if not my_data then
        return
    end

    if Logic and Logic.print_paired_portals then
        Logic.print_paired_portals(my_data.id, ctx.player)
    end
end

-- 预览切换按钮：根据当前状态切换预览显示，并更新按钮图标
CLICK_HANDLERS["rift_rail_toggle_preview_button"] = function(ctx)
    local my_data = get_context_portaldata(ctx)
    if not my_data then
        return
    end

    local current_settings = storage.rift_rail_player_settings[ctx.player.index]
    if current_settings then
        -- 布尔值翻转并重建窗口，让图标与预览状态立即同步
        current_settings.show_preview = not current_settings.show_preview
        GUI.build_or_update(ctx.player, my_data.shell)
    end
end

--- 处理打开实体界面事件：放行内部车站原生 GUI，拦截其余组件打开控制核心面板
---@param event EventData.on_gui_opened
function GUI.handle_opened(event)
    local entity = event.entity
    if not (entity and entity.valid) or entity.name == "rift-rail-station" then
        return
    end

    if State.get_portaldata(entity) then
        GUI.build_or_update(game.get_player(event.player_index), entity)
    end
end

function GUI.handle_click(event)
    local ctx = build_click_context(event)
    if not ctx then
        return
    end

    local handler = CLICK_HANDLERS[ctx.el_name]
    if handler then
        handler(ctx)
    end
end

function GUI.handle_switch_state_changed(event)
    if not (event.element and event.element.valid) then
        return
    end

    local player = game.get_player(event.player_index)
    local el_name = event.element.name

    local frame = player.gui.screen.rift_rail_main_frame
    if not (frame and frame.valid) then
        return
    end

    local my_data = State.get_portaldata_by_unit_number(frame.tags.unit_number)
    if not my_data then
        return
    end

    if el_name == "rift_rail_mode_switch" then
        local state = event.element.switch_state
        local mode = "neutral"
        if state == "left" then
            mode = "entry"
        end
        if state == "right" then
            mode = "exit"
        end
        remote.call("RiftRail", "set_portal_mode", player.index, my_data.id, mode)
    end
end

function GUI.handle_checked_state_changed(event)
    if not (event.element and event.element.valid) then
        return
    end
    local player = game.get_player(event.player_index)
    local frame = player.gui.screen.rift_rail_main_frame
    if not frame then
        return
    end
    local my_data = State.get_portaldata_by_unit_number(frame.tags.unit_number)
    if not my_data then
        return
    end

    if event.element.name == "rift_rail_cs2_checkbox" then
        remote.call("RiftRail", "set_cs2_enabled", player.index, my_data.id, event.element.state)
    elseif event.element.name == "rift_rail_ltn_checkbox" then
        remote.call("RiftRail", "set_ltn_enabled", player.index, my_data.id, event.element.state)
    elseif event.element.name == "rift_rail_show_stats_check" then
        if storage.rift_rail_player_settings[player.index] then
            storage.rift_rail_player_settings[player.index].show_stats = event.element.state
            -- 立刻刷新 GUI，展开或收起运行档案，并获取最新数据
            GUI.build_or_update(player, my_data.shell)
        end
    end
end

function GUI.handle_confirmed(event)
    if not (event.element and event.element.valid) then
        return
    end
    if event.element.name == "rift_rail_rename_textfield" then
        local player = game.get_player(event.player_index)
        local frame = player and player.valid and player.gui.screen.rift_rail_main_frame
        if not (frame and frame.valid) then
            return
        end

        confirm_rename(player, frame, event.control == true)
    end
end

-- 处理关闭事件
function GUI.handle_close(event)
    -- event.element 是刚刚被关闭的那个界面元素
    local element = event.element

    if element and element.valid and element.name == "rift_rail_main_frame" then
        -- 玩家关闭主界面时，彻底清空远程实体上的全息高亮锁定框
        GUI.clear_preview_render(event.player_index)
        element.destroy()
    end
end

function GUI.handle_selection_state_changed(event, frame_override)
    if not (event and event.element and event.element.valid) then
        return
    end
    if not frame_override and event.element.name ~= "rift_rail_target_dropdown" then
        return
    end

    local player = game.get_player(event.player_index)
    local frame = frame_override or player.gui.screen.rift_rail_main_frame
    if not (frame and frame.valid) then
        return
    end

    local dropdown = event.element
    local selected_index = dropdown.selected_index

    -- 如果选中了分隔符，则禁用所有相关按钮并立刻停止执行
    local is_paired_map = dropdown.tags.is_paired_map
    local status = is_paired_map and is_paired_map[selected_index]

    -- 检查状态是否有效 (既不是 nil 也不是占位符)
    if status == nil or status == "separator" then
        set_control_enabled(frame, {
            "rift_rail_action_button",
            "rift_rail_set_default_button",
            "rift_rail_remote_view_button",
        }, false)

        return
    end

    local action_button = find_element_recursively(frame, "rift_rail_action_button")
    if not (action_button and action_button.valid) then
        return
    end

    -- 更新按钮状态
    if is_paired_map[selected_index] == true then
        action_button.caption = { "gui.rift-rail-btn-unpair" }
        action_button.style = "red_button"
    else
        action_button.caption = { "gui.rift-rail-btn-pair" }
        action_button.style = "button"
    end
    action_button.enabled = true

    -- 刷新预览
    local my_data = State.get_portaldata_by_unit_number(frame.tags.unit_number)
    if not my_data then
        return
    end

    local new_selected_id = dropdown.tags.ids[selected_index]
    my_data.last_selected_source_id = new_selected_id

    if not frame_override then
        local update_success = GUI.update_camera_preview(player, frame, new_selected_id)
        if not update_success then
            GUI.build_or_update(player, my_data.shell)
        end
    end
end

-- 只刷新摄像头预览区域
-- player: 玩家对象
-- frame: 主窗口frame对象
-- target_id: 目标portal id
-- partner_data: portal数据（可选，若未传则自动查找）
-- 只刷新摄像头属性，不销毁重建
-- 返回 true 表示更新成功，返回 false 表示没找到控件（需要外部重建）
function GUI.update_camera_preview(player, frame, target_id)
    if not (frame and frame.valid and target_id) then
        return false
    end

    -- 2. 查找 标题按钮(Button) 和 摄像头(Camera)
    local title_btn = find_element_recursively(frame, "rift_rail_remote_view_button")
    local camera_widget = find_element_recursively(frame, "rift_rail_preview_camera")

    -- 如果找不到控件（说明之前可能没勾选预览），返回 false，让外部去执行完整的 build_or_update
    if not (title_btn and title_btn.valid and camera_widget and camera_widget.valid) then
        return false
    end

    -- 3. 获取目标数据
    local partner = State.get_portaldata_by_id(target_id)
    if not (partner and partner.shell and partner.shell.valid) then
        return true
    end

    -- 4. 直接修改属性（无闪烁切换）
    local partner_title = partner.name .. " [" .. partner.shell.surface.name .. "]"
    title_btn.caption = partner_title

    -- 同步更新按钮的可点击状态（防瞎点）与完整名称提示
    local dropdown = find_element_recursively(frame, "rift_rail_target_dropdown")
    if dropdown and dropdown.tags and dropdown.tags.is_paired_map then
        local is_paired = (dropdown.tags.is_paired_map[dropdown.selected_index] == true)
        title_btn.enabled = is_paired
        title_btn.tooltip = is_paired and { "", partner_title, "\n", { "gui.rift-rail-btn-view" } } or partner_title
    end

    -- 修改摄像头视角
    camera_widget.position = partner.shell.position
    camera_widget.surface_index = partner.shell.surface.index

    -- 切换摄像头目标后，立刻补发更新雷达高亮锁定框
    GUI.draw_preview_render(player, partner.shell)
    return true
end

return GUI
