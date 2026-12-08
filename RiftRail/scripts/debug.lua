-- scripts/debug.lua
-- 【Rift Rail - 开发期诊断与性能探针工具箱】
-- 定位：平时零侵入、零常驻日志；受地图运行时设置 "rift-rail-enable-debug-commands" 控制（默认关闭）。

local Debug = {}

local SETTING_NAME = "rift-rail-enable-debug-commands"

---@type table<string, table>
local MODULES = {}

local commands_registered = false

-- ============================================================================
-- 1. 通用输出与权限/开关守卫
-- ============================================================================

local function reply(event, msg)
    local player = event and event.player_index and game.get_player(event.player_index)
    if player and player.valid then
        player.print(msg)
        return
    end
    game.print(msg)
end

local function is_debug_enabled()
    local setting = settings and settings.global and settings.global[SETTING_NAME]
    return setting ~= nil and setting.value == true
end

local function check_access(event)
    if not is_debug_enabled() then
        reply(event, { "", "[color=yellow]", { "debug.disabled" }, "[/color]" })
        return false
    end
    if not (event and event.player_index) then
        return true -- 服务器控制台始终允许
    end
    local player = game.get_player(event.player_index)
    if player and player.valid and player.admin then
        return true
    end
    if player and player.valid then
        player.print({ "", "[color=red]", { "debug.admin-only" }, "[/color]" })
    end
    return false
end

-- ============================================================================
-- 2. 热插拔性能探针 (/rr-prof)
-- ============================================================================

local prof_state = {
    active = false,
    start_tick = 0,
    target_scope = "all",
    wrapped = {}, -- { { mod_name, mod_table, fn_name, orig_fn, calls, total } }
}

local SKIP_WRAP_KEYS = {
    init = true,
}

local function wrap_module_functions(mod_name, mod_table)
    if type(mod_table) ~= "table" then
        return 0
    end
    local fn_names = {}
    for k, v in pairs(mod_table) do
        if type(k) == "string" and type(v) == "function" and not SKIP_WRAP_KEYS[k] then
            table.insert(fn_names, k)
        end
    end
    table.sort(fn_names)

    local wrapped_count = 0
    for _, fn_name in ipairs(fn_names) do
        local orig_fn = mod_table[fn_name]
        local entry = {
            mod_name = mod_name,
            mod_table = mod_table,
            fn_name = fn_name,
            orig_fn = orig_fn,
            calls = 0,
            total = helpers.create_profiler(true), -- 初始暂停，仅累计真实执行时间
        }
        mod_table[fn_name] = function(...)
            local timer = helpers.create_profiler()
            local r1, r2, r3, r4 = orig_fn(...)
            timer.stop()
            entry.total.add(timer)
            entry.calls = entry.calls + 1
            return r1, r2, r3, r4
        end
        table.insert(prof_state.wrapped, entry)
        wrapped_count = wrapped_count + 1
    end
    return wrapped_count
end

local function restore_wrapped_functions()
    for _, entry in ipairs(prof_state.wrapped) do
        if entry.mod_table and entry.orig_fn then
            entry.mod_table[entry.fn_name] = entry.orig_fn
        end
    end
end

local function find_module_insensitive(name)
    if MODULES[name] then
        return name, MODULES[name]
    end
    local lower = name:lower()
    for mod_name, mod_table in pairs(MODULES) do
        if mod_name:lower() == lower then
            return mod_name, mod_table
        end
    end
    return nil, nil
end

local function start_profiling(event, scope)
    local target = (scope and scope ~= "") and scope or "all"
    prof_state.wrapped = {}
    local total_fns = 0

    if target == "all" then
        local names = {}
        for name in pairs(MODULES) do
            table.insert(names, name)
        end
        table.sort(names)
        for _, name in ipairs(names) do
            total_fns = total_fns + wrap_module_functions(name, MODULES[name])
        end
    else
        local matched_name, mod = find_module_insensitive(target)
        if not mod then
            reply(event, { "", "[color=red]", { "debug.prof-module-not-found", target }, "[/color]" })
            return
        end
        target = matched_name
        total_fns = wrap_module_functions(target, mod)
    end

    prof_state.active = true
    prof_state.start_tick = game.tick
    prof_state.target_scope = target
    reply(event, { "", "[color=green]", { "debug.prof-started", target, tostring(total_fns) }, "[/color]" })
end

local function stop_profiling(event)
    restore_wrapped_functions()
    local elapsed_ticks = math.max(0, game.tick - prof_state.start_tick)
    local active_entries = {}
    for _, entry in ipairs(prof_state.wrapped) do
        if entry.calls > 0 then
            table.insert(active_entries, entry)
        end
    end

    -- 按调用次数降序排列，便于优先关注高频调用函数
    table.sort(active_entries, function(a, b)
        if a.calls ~= b.calls then
            return a.calls > b.calls
        end
        return (a.mod_name .. "." .. a.fn_name) < (b.mod_name .. "." .. b.fn_name)
    end)

    local scope = prof_state.target_scope
    prof_state.active = false
    prof_state.wrapped = {}

    local header = { "debug.prof-stopped-header", scope, tostring(elapsed_ticks), tostring(#active_entries) }
    reply(event, { "", "[color=cyan]", header, "[/color]" })
    log(header)

    if #active_entries == 0 then
        reply(event, { "debug.prof-no-hits" })
        return
    end

    for _, entry in ipairs(active_entries) do
        local label = entry.mod_name .. "." .. entry.fn_name
        reply(event, { "debug.prof-entry", label, tostring(entry.calls), entry.total })
        log({ "", "[RiftRail Perf] ", label, " | calls=", tostring(entry.calls), " | total=", entry.total })
    end
end

local function handle_prof_command(event)
    if not check_access(event) then
        return
    end
    local param = event.parameter and event.parameter:match("^%s*(.-)%s*$") or ""
    local lower = param:lower()

    if lower == "list" then
        local names = {}
        for name in pairs(MODULES) do
            table.insert(names, name)
        end
        table.sort(names)
        reply(event, { "debug.prof-available-modules", table.concat(names, ", ") })
        return
    end

    -- 不传参数时一键切换：未开启 -> 开启全模块；已开启 -> 停止并输出结果
    if param == "" then
        if prof_state.active then
            stop_profiling(event)
        else
            start_profiling(event, "all")
        end
        return
    end

    if lower == "stop" then
        if not prof_state.active then
            reply(event, { "", "[color=yellow]", { "debug.prof-not-active" }, "[/color]" })
            return
        end
        stop_profiling(event)
        return
    end

    local target = param:match("^start%s+(.+)$") or (lower ~= "start" and param or "all")
    if prof_state.active then
        reply(event, { "", "[color=yellow]", { "debug.prof-already-active" }, "[/color]" })
        return
    end
    start_profiling(event, target)
end

-- ============================================================================
-- 3. CS2 路由缓存透视 (/rr-cs2)
-- ============================================================================

local function handle_cs2_command(event)
    if not check_access(event) then
        return
    end
    if not (script.active_mods and script.active_mods["cybersyn2"]) then
        reply(event, { "debug.cs2-not-active" })
        return
    end

    local dirty = storage and storage.rr_cs2_route_cache_dirty
    local cache = storage and storage.rr_cs2_route_cache
    if not (cache and cache.by_surface) then
        reply(event, { "debug.cs2-cache-empty", tostring(dirty) })
        return
    end

    local groups = {}
    for from_idx, by_to in pairs(cache.by_surface) do
        local from_surf = game.surfaces[from_idx]
        local from_name = from_surf and from_surf.name or tostring(from_idx)
        for to_idx, bucket in pairs(by_to) do
            local edges = bucket.flat_edges or {}
            if #edges > 0 then
                local to_surf = game.surfaces[to_idx]
                local to_name = to_surf and to_surf.name or tostring(to_idx)
                local pairs_str = {}
                for _, e in ipairs(edges) do
                    table.insert(pairs_str, tostring(e.entry_id) .. "->" .. tostring(e.exit_id))
                end
                table.insert(groups, {
                    key = from_name .. " -> " .. to_name,
                    from_name = from_name,
                    to_name = to_name,
                    count = tostring(#edges),
                    edges_str = table.concat(pairs_str, ", "),
                })
            end
        end
    end

    table.sort(groups, function(a, b)
        return a.key < b.key
    end)
    reply(event, { "", "[color=cyan]", { "debug.cs2-header", tostring(#groups), tostring(dirty) }, "[/color]" })
    if #groups == 0 then
        reply(event, { "debug.cs2-no-edges" })
        return
    end
    for _, g in ipairs(groups) do
        reply(event, { "debug.cs2-edge-line", g.from_name, g.to_name, g.count, g.edges_str })
    end
end

-- ============================================================================
-- 4. 设置变更监听与初始化
-- ============================================================================

function Debug.on_settings_changed(event)
    if not event or event.setting ~= SETTING_NAME then
        return
    end
    if not is_debug_enabled() and prof_state.active then
        restore_wrapped_functions()
        prof_state.active = false
        prof_state.wrapped = {}
        game.print({ "", "[color=yellow]", { "debug.prof-disabled-auto-stop" }, "[/color]" })
    end
end

function Debug.init(modules)
    MODULES = modules or {}
    if commands_registered then
        return
    end
    commands_registered = true

    commands.add_command("rr-prof", { "debug.cmd-prof-desc" }, handle_prof_command)
    commands.add_command("rr-cs2", { "debug.cmd-cs2-desc" }, handle_cs2_command)
end

return Debug
