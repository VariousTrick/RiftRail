-- control.lua
-- Rift Rail - 主入口
-- 功能：事件分发、日志管理、模块加载
-- 更新：集成传送逻辑、补全玩家传送、事件分流

-- ==========================================================================
-- Rift Rail 自定义事件ID注册（供外部模组监听）
-- ==========================================================================
RiftRail = {} -- 创建一个全局可访问的表
RiftRail.Events = RiftRail.Events or {}
RiftRail.Events.TrainDeparting = script.generate_event_name()
RiftRail.Events.TrainTeleportTransfer = script.generate_event_name()
RiftRail.Events.TrainArrived = script.generate_event_name()

-- 3. 加载模块
local flib_util = require("util") -- 引入官方库，命名为 flib_util 避免和自己的 Util 冲突
local Builder = require("scripts.builder")
local Remote = require("scripts.remote")
local GUI = require("scripts.gui")
local State = require("scripts.state")
local Logic = require("scripts.logic")
local Schedule = require("scripts.schedule")
local Util = require("scripts.util")
local Teleport = require("scripts.teleport")
local TeleportMath = require("scripts.teleport_system.teleport_math")
local TeleportFactory = require("scripts.teleport_system.teleport_factory")
local TeleportUtils = require("scripts.teleport_system.teleport_utils")
local LTN = require("scripts.compat.ltn")
local CS2Compat = require("scripts.compat.cs2")
local AWCompat = require("scripts.compat.aw")
local TickDispatcher = require("scripts.tick_dispatcher")
local Migrations = require("scripts.migrations")
local Maintenance = require("scripts.maintenance")
local Stats = require("scripts.stats")
local Notifier = require("scripts.notifier")
local Debug = require("scripts.debug")
-- 仅当玩家安装并启用了 informatron 模组时，才加载并注册说明书接口
if script.active_mods["informatron"] then
    local InformatronSetup = require("scripts.compat.informatron")
    InformatronSetup.setup_interface()
end

-- 给 Builder 注入 CybersynSE (用于拆除清理)
if Builder.init then
    Builder.init({
        flib_util = flib_util,
        State     = State,
        Logic     = Logic,
        Util      = Util,
    })
end

-- 优先加载独立观察者
if Stats.init then
    Stats.init({
        State     = State,
    })
end

-- 初始化 LTN 模块
if LTN.init then
    LTN.init({
        State     = State,
        Stats     = Stats,
    })
end

if CS2Compat.init then
    CS2Compat.init({
        State     = State,
        Stats     = Stats,
    })
end

if Schedule.init then
    Schedule.init({})
end

if Util.init then
    Util.init({})
end

if AWCompat.init then
    AWCompat.init({})
end

if TeleportFactory.init then
    TeleportFactory.init({
        Util      = Util,
        Math      = TeleportMath,
    })
end

if TeleportUtils.init then
    TeleportUtils.init({
        Math      = TeleportMath,
        State     = State,
    })
end

-- 注入 Teleport 依赖
if Teleport.init then
    Teleport.init({
        State         = State,
        Util          = Util,
        Schedule      = Schedule,
        Math          = TeleportMath,
        Factory       = TeleportFactory,
        TeleportUtils = TeleportUtils,
        AwCompat      = AWCompat,
        Events        = RiftRail.Events,
    })
end

if TickDispatcher.init then
    TickDispatcher.init({
        Teleport = Teleport,
    })
end

if Notifier.init then
    Notifier.init({
        State     = State,
    })
end

-- 给 Logic 注入 CybersynSE (用于GUI开关)
if Logic.init then
    Logic.init({
        State     = State,
        GUI       = GUI,
        LTN       = LTN,
        CS2       = CS2Compat,
        Notifier  = Notifier,
    })
end

if GUI.init then
    GUI.init({
        State    = State,
        Util     = Util,
        Logic    = Logic,
    })
end

-- 初始化 Migrations 模块
if Migrations.init then
    Migrations.init({
        State        = State,
        LTN          = LTN,
        Util         = Util,
        TeleportMath = TeleportMath,
        Builder      = Builder,
    })
end

-- 给 Remote 注入依赖
if Remote.init then
    Remote.init({
        State     = State,
        Logic     = Logic,
        Builder   = Builder,
        GUI       = GUI,
        CS2       = CS2Compat,
    })
end

if Maintenance.init then
    Maintenance.init({
        State     = State,
        LTN       = LTN,
        CS2       = CS2Compat,
        Util      = Util,
        Builder   = Builder,
    })
end

if Debug.init then
    Debug.init({
        Teleport       = Teleport,
        TeleportMath   = TeleportMath,
        TeleportFactory = TeleportFactory,
        TeleportUtils  = TeleportUtils,
        Logic          = Logic,
        Builder        = Builder,
        Schedule       = Schedule,
        State          = State,
        CS2Compat      = CS2Compat,
        LTN            = LTN,
        GUI            = GUI,
        Notifier       = Notifier,
        Maintenance    = Maintenance,
        Util           = Util,
    })
end

-- ============================================================================
-- 5. 事件注册
-- ============================================================================

script.on_event(defines.events.on_player_joined_game, function(event)
    local player = game.get_player(event.player_index)
    player.print({ "messages.rift-rail-welcome" })
end)

-- 实体过滤器：只监听本模组相关的实体
local rr_filters = {
    { filter = "name", name = "rift-rail-entity" },
    { filter = "name", name = "rift-rail-placer-entity" },
    { filter = "name", name = "rift-rail-collider" },
    { filter = "name", name = "rift-rail-station" },
    { filter = "name", name = "rift-rail-core" },
    { filter = "name", name = "rift-rail-signal" },
    { filter = "name", name = "rift-rail-internal-rail" },
    { filter = "name", name = "rift-rail-blocker" },
    { filter = "name", name = "rift-rail-lamp" },
}

-- A. 建造事件 (拆分优化版 - 修正 API 限制)
-- 1. 原生建造 (玩家): 单独注册 + 过滤器
script.on_event(defines.events.on_built_entity, Builder.on_built, rr_filters)

-- 2. 原生建造 (机器人): 单独注册 + 过滤器
script.on_event(defines.events.on_robot_built_entity, Builder.on_built, rr_filters)

-- 3. 脚本建造: 不支持过滤器，保持批量注册 (无变化)
script.on_event({
    defines.events.script_raised_built,
    defines.events.script_raised_revive,
}, Builder.on_built)

-- 4. 太空平台建造: 单独注册 + 过滤器
if defines.events.on_space_platform_built_entity then
    script.on_event(defines.events.on_space_platform_built_entity, Builder.on_built, rr_filters)
end

-- B. 拆除/挖掘事件 (拆分优化版 - 修正 API 限制)
-- 定义处理函数 (保持不变)
local function on_mined_handler(event)
    Builder.on_destroy(event, event.player_index)
end

-- 1. 原生拆除 (玩家): 单独注册 + 过滤器
script.on_event(defines.events.on_player_mined_entity, on_mined_handler, rr_filters)

-- 2. 原生拆除 (机器人): 单独注册 + 过滤器
script.on_event(defines.events.on_robot_mined_entity, on_mined_handler, rr_filters)

-- 3. 太空平台拆除: 单独注册 + 过滤器
if defines.events.on_space_platform_mined_entity then
    script.on_event(defines.events.on_space_platform_mined_entity, on_mined_handler, rr_filters)
end

-- 4. 基于注册的实体销毁监听
-- 处理不支持过滤器的底层强制销毁事件
script.on_event(defines.events.on_object_destroyed, function(event)
    Builder.on_silent_destroyed(event.registration_number)
end)

-- C. 死亡事件分流 (on_entity_died)
-- 加入过滤器，此时虫子死亡绝对不会触发此函数，彻底消除战斗卡顿
script.on_event(defines.events.on_entity_died, function(event)
    local entity = event.entity
    if not (entity and entity.valid) then
        return
    end

    if entity.name == "rift-rail-collider" then
        -- 情况1: 碰撞器死亡 -> 触发传送逻辑
        TickDispatcher.handle_collider_died(event)
    elseif entity.name == "rift-rail-entity" then
        -- 情况2: 建筑主体死亡 -> 触发拆除逻辑
        Builder.on_destroy(event)
    end
    -- 对于其他任何实体（火车、虫子、树）的死亡，我们一概不管
end, rr_filters)

-- E. 注册 LTN 事件（在运行时可用时）
local function register_ltn_events()
    if remote.interfaces["logistic-train-network"] then
        local ok1, ev1 = pcall(remote.call, "logistic-train-network", "on_stops_updated")
        if ok1 and ev1 then
            script.on_event(ev1, function(e)
                LTN.on_stops_updated(e)
            end)
        end

        local ok2, ev2 = pcall(remote.call, "logistic-train-network", "on_dispatcher_updated")
        if ok2 and ev2 then
            script.on_event(ev2, function(e)
                LTN.on_dispatcher_updated(e)
            end)
        end
    end
end

-- ============================================================================
-- 6. GUI 事件 (保持不变)
-- ============================================================================

script.on_event(defines.events.on_entity_renamed, Logic.on_entity_renamed)

script.on_event(defines.events.on_gui_opened, function(event)
    local entity = event.entity

    -- 增加例外判断
    if entity and entity.valid then
        -- 如果打开的是内部车站，直接返回，不执行拦截
        -- 这样引擎就会默认打开车站的原生 GUI
        if entity.name == "rift-rail-station" then
            return
        end

        -- 其他组件（外壳、核心等）继续保持拦截，打开自定义 GUI
        if State.get_portaldata(entity) then
            GUI.build_or_update(game.get_player(event.player_index), entity)
        end
    end
end)

script.on_event(defines.events.on_gui_click, GUI.handle_click)
script.on_event(defines.events.on_gui_switch_state_changed, GUI.handle_switch_state_changed)
script.on_event(defines.events.on_gui_checked_state_changed, GUI.handle_checked_state_changed)
script.on_event(defines.events.on_gui_confirmed, GUI.handle_confirmed)
script.on_event(defines.events.on_gui_selection_state_changed, GUI.handle_selection_state_changed)
script.on_event(defines.events.on_gui_closed, GUI.handle_close)
script.on_event(defines.events.on_entity_cloned, Builder.on_cloned, {
    { filter = "name", name = "rift-rail-entity" },
})
script.on_event(defines.events.on_player_setup_blueprint, Builder.on_setup_blueprint)
script.on_event(defines.events.on_entity_settings_pasted, Builder.on_settings_pasted)
script.on_event(defines.events.on_runtime_mod_setting_changed, function(event)
    Maintenance.on_settings_changed(event)
    Debug.on_settings_changed(event)
end)

script.on_event(RiftRail.Events.TrainArrived, function(event)
    Stats.on_train_arrived(event)
    -- cs2 事件通知
    CS2Compat.on_train_arrived(event)
end)

script.on_event(RiftRail.Events.TrainDeparting, function(event)
    -- 预留的通用“列车离站”事件，第三方模组可在此处挂载离站状态清理逻辑
end)

script.on_event(RiftRail.Events.TrainTeleportTransfer, function(event)
    -- ltn 专属兼容：在此阶段进行任务的极速接管，避免出现物流状态丢失
    LTN.on_train_teleport_transfer(event)
end)

-- 延迟加载事件注册
-- on_init: 只在创建新游戏时运行
script.on_init(function()
    State.setup_new_game()
    register_ltn_events() -- 注册 LTN 事件（若可用）
    TickDispatcher.sync_teleport_tick_registration()
end)

-- on_configuration_changed: 处理模组更新或配置变更
script.on_configuration_changed(function(event)
    -- 1. 确保基础表结构存在 (为老存档打补丁)
    State.patch_missing_root_tables()
    State.reset_legacy_destroy_tracking_state()

    -- 2. 执行所有深层数据迁移任务
    Migrations.run_all()
    TickDispatcher.sync_teleport_tick_registration()
end)

-- on_load: 只在加载存档时运行
-- 使用独立的 script.on_load 函数，它不依赖 defines 表
script.on_load(function(event)
    register_ltn_events()
    TickDispatcher.sync_teleport_tick_registration()
end)
