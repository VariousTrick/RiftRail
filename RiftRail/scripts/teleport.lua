-- scripts/teleport.lua
-- 【Rift Rail - 传送核心模块】
-- 功能：处理火车传送的完整运行时逻辑
---@diagnostic disable: need-check-nil, param-type-mismatch

local Teleport = {}

Teleport.STATE = {
    DORMANT = 0,
    QUEUED = 1,
    TELEPORTING = 2,
    REBUILDING = 3,
}
-- =================================================================================
-- 【事件广播模块】 - 集中处理自定义API事件的触发
-- =================================================================================
local Events = nil
-- 负责触发“出发”事件
--- 详细参考文档：[API中文指南](../../doc/API_CN.md)
--- Detailed reference documentation：[API ENGLISH guide](../../doc/API_EN.md)
local function raise_departing_event(entry_portaldata, train_to_depart)
    if not (entry_portaldata and entry_portaldata.shell and train_to_depart and train_to_depart.valid) then
        return
    end

    local shell = entry_portaldata.shell
    local surface = entry_portaldata.surface

    -- 通过依赖注入的 Events 获取事件ID
    if not Events or not Events.TrainDeparting then
        return
    end
    script.raise_event(Events.TrainDeparting, {
        train = train_to_depart,       -- 老车实体
        train_id = train_to_depart.id, -- 老车 ID
        source_teleporter = shell,
        source_teleporter_id = shell.unit_number,
        source_surface = surface,
        source_surface_index = surface.index,
    })
end

--- 负责触发“传送开始”事件 (给需要交接 ID 的 LTN 专属环节使用)
--- 详细参考文档：[API中文指南](../../doc/API_CN.md)
--- Detailed reference documentation：[API ENGLISH guide](../../doc/API_EN.md)
local function raise_teleport_transfer_event(old_train_id, new_train, entry_unit_number, exit_unit_number)
    if not Events or not Events.TrainTeleportTransfer then
        return
    end
    script.raise_event(Events.TrainTeleportTransfer, {
        old_train_id = old_train_id,
        new_train_id = new_train.id,
        new_train = new_train,
        entry_unit_number = entry_unit_number,
        exit_unit_number = exit_unit_number,
    })
end

-- 负责触发“抵达”事件
--- 详细参考文档：[API中文指南](../../doc/API_CN.md)
--- Detailed reference documentation：[API ENGLISH guide](../../doc/API_EN.md)
local function raise_arrived_event(entry_portaldata, exit_portaldata, final_train, restored_guis)
    if not (entry_portaldata and exit_portaldata and exit_portaldata.shell and final_train and final_train.valid) then
        return
    end

    local exit_shell = exit_portaldata.shell
    local exit_surface = exit_portaldata.surface
    local entry_surface = entry_portaldata.surface

    -- 通过依赖注入的 Events 获取事件ID
    if not Events or not Events.TrainArrived then
        return
    end
    script.raise_event(Events.TrainArrived, {
        train = final_train,
        train_id = final_train.id,
        old_train_id = exit_portaldata.old_train_id,
        source_surface = entry_surface,
        source_surface_index = entry_surface.index,
        destination_teleporter = exit_shell,
        destination_teleporter_id = exit_shell.unit_number,
        destination_surface = exit_surface,
        destination_surface_index = exit_surface.index,
        restored_guis = restored_guis,
        entry_unit_number = entry_portaldata.unit_number,
        exit_unit_number = exit_portaldata.unit_number,
    })
end

-- =================================================================================
-- 依赖系统
-- =================================================================================
---@type StateModule
local State = nil
---@type UtilModule
local Util = nil
---@type ScheduleModule
local Schedule = nil
---@type table
local Math = nil
---@type table
local Factory = nil
---@type table
local TeleportUtils = nil

-- 1. 定义一个空的日志函数占位符
function Teleport.init(deps)
    State = deps.State
    Util = deps.Util
    Schedule = deps.Schedule
    Math = deps.Math
    Factory = deps.Factory
    TeleportUtils = deps.TeleportUtils
    if deps.Events then
        Events = deps.Events
    end
end

-- =================================================================================
-- 活跃列表管理辅助函数 (GC 优化)
-- =================================================================================

-- 添加到活跃列表
-- 【性能重构】使用二分查找插入，替换 table.sort
local function add_to_active(portaldata)
    if not portaldata or not portaldata.unit_number then
        return
    end
    -- 将传送门加入活跃列表
    if storage.active_teleporters[portaldata.unit_number] then
        return -- 已经在列表中，无需重复添加
    end

    storage.active_teleporters[portaldata.unit_number] = portaldata
    local list = storage.active_teleporter_list
    local unit_number = portaldata.unit_number

    -- 二分查找确定插入位置
    local low, high = 1, #list
    local pos = #list + 1
    while low <= high do
        local mid = math.floor((low + high) / 2)
        if list[mid].unit_number > unit_number then
            pos = mid
            high = mid - 1
        else
            low = mid + 1
        end
    end
    table.insert(list, pos, portaldata)
end

-- =========================================================================
-- 入口速度控制：施加"脉冲推力" (事件驱动核心)
-- =========================================================================
---@param entry_portaldata PortalData 入口数据 / Entry portal data
---@param exit_portaldata PortalData 出口数据 / Exit portal data
local function apply_entry_pulse(entry_portaldata, exit_portaldata)
    local entry_car = entry_portaldata.entry_car
    if not (entry_car and entry_car.valid) then
        return
    end

    local train = entry_car.train
    if not (train and train.valid) then
        return
    end

    -- 强制入口手动模式。
    if not train.manual_mode then
        train.manual_mode = true
    end

    -- 1. 获取目标速度大小
    local target_speed = (exit_portaldata and exit_portaldata.cached_teleport_speed) or settings.global["rift-rail-teleport-speed"].value

    -- 2. 重新计算当前入口列车应该进入入口的方向（正向/反向），并将其转化为速度符号
    local entry_sign = -1 * Math.calculate_speed_sign(train, entry_portaldata)

    -- 3. 施加 10 速度迫使列车"靠近/吸入"传送门
    train.speed = target_speed * 10 * entry_sign

end

-- =================================================================================
-- 辅助函数：从列车时刻表中读取目标ID信号 (riftrail-go-to-id)
-- =================================================================================
---@param train LuaTrain 要读取的列车 / The train to read
---@return integer|nil 目标传送门ID / Target portal ID
local function get_circuit_go_to_id(train)
    if not (train and train.valid and train.schedule) then
        return nil
    end
    local current_sched = train.schedule
    local records = current_sched.records
    if not records then
        return nil
    end

    -- 读取当前站点的等待条件
    local current_record = records[current_sched.current]
    if current_record and current_record.wait_conditions then
        for _, cond in pairs(current_record.wait_conditions) do
            -- 读取 riftrail-go-to-id 信号的值
            -- LTN兼容模块或玩家手动设置都会使用这个信号
            if cond.type == "circuit" and cond.condition then
                local signal = cond.condition.first_signal
                if signal and signal.name == "riftrail-go-to-id" then
                    return cond.condition.constant -- 返回目标传送门的自定义ID
                end
            end
        end
    end
    return nil
end

-- =================================================================================
-- 辅助函数：从入口电路网络读取目标ID信号 (riftrail-go-to-id)
-- =================================================================================
---@param entry_portaldata PortalData 入口数据 / Entry portal data
---@return integer|nil 目标传送门ID / Target portal ID
local function get_entry_circuit_go_to_id(entry_portaldata)
    if not entry_portaldata then
        return nil
    end

    local signal_source = State.get_station(entry_portaldata)
    if not (signal_source and signal_source.valid) then
        signal_source = entry_portaldata.shell
    end

    if not (signal_source and signal_source.valid and signal_source.get_signal) then
        return nil
    end

    local signal_id = {
        type = "virtual",
        name = "riftrail-go-to-id",
    }

    local value = signal_source.get_signal(signal_id, defines.wire_connector_id.circuit_red, defines.wire_connector_id.circuit_green)
    if value and value ~= 0 then
        return value
    end

    return nil
end

---@param entry_portaldata PortalData 入口数据 / Entry portal data
---@param target_id integer|nil 目标出口ID / Target exit id
---@return PortalData|nil 目标出口数据 / Target exit portal data
local function resolve_valid_target(entry_portaldata, target_id)
    if not (entry_portaldata and target_id) then
        return nil
    end

    local targets = entry_portaldata.target_ids
    if not (targets and targets[target_id]) then
        return nil
    end

    local target_portal = State.get_portaldata_by_id(target_id)
    if not (target_portal and target_portal.shell and target_portal.shell.valid) then
        return nil
    end

    return target_portal
end
-- =================================================================================
-- 目标选择器 (v4.0 - 统一使用 riftrail-go-to-id 信号)
-- =================================================================================
-- 优先级 1: 列车时刻表中的 go-to-id 信号
-- 优先级 2: 入口电路网络中的 go-to-id 信号
-- 优先级 3: 默认返回第一个可用出口 (兜底)
---@param entry_portaldata PortalData 入口数据 / Entry portal data
---@return PortalData|nil 目标出口数据 / Target exit portal data
local function select_target_exit(entry_portaldata)
    -- [防御性检查 1] 确保入口数据存在
    if not entry_portaldata then
        return nil
    end

    -- [防御性检查 2] 确保 target_ids 是一个有效的表
    local targets = entry_portaldata.target_ids
    if type(targets) ~= "table" then
        return nil
    end

    -- [防御性检查 3] 确保表不为空 (使用 next 前再次确认)
    local first_id, _ = next(targets)
    if not first_id then
        return nil -- 列表是空的
    end

    -- [极速通道] 检查是否只有一个目标
    -- 此时 first_id 必定存在，我们检查是否有第二个
    if not next(targets, first_id) then
        return resolve_valid_target(entry_portaldata, first_id)
    end

    -- 多出口优先使用缓存出口
    local cached_target = resolve_valid_target(entry_portaldata, entry_portaldata.waiting_target_exit_id)
    if cached_target then
        return cached_target
    end

    -- A. 获取列车对象
    local train = nil
    if entry_portaldata.waiting_car and entry_portaldata.waiting_car.valid then
        train = entry_portaldata.waiting_car.train
    end
    if not train and entry_portaldata.entry_car and entry_portaldata.entry_car.valid then
        train = entry_portaldata.entry_car.train
    end

    -- [优先级 1] 列车时刻表信号
    local train_target_id = nil
    local train_target_portal = nil
    if train then
        train_target_id = get_circuit_go_to_id(train)
        train_target_portal = resolve_valid_target(entry_portaldata, train_target_id)
        if train_target_portal then
            return train_target_portal
        end

        if train_target_id then
            game.print({ "messages.rift-rail-error-invalid-go-to-id-train", train_target_id, entry_portaldata.id })
        end
    end

    -- [优先级 2] 入口电路信号（列车信号不存在或无效时尝试）
    local entry_target_id = nil
    if not train_target_portal then
        entry_target_id = get_entry_circuit_go_to_id(entry_portaldata)
    end

    local entry_target_portal = resolve_valid_target(entry_portaldata, entry_target_id)
    if entry_target_portal then
        return entry_target_portal
    end

    if entry_target_id then
        game.print({ "messages.rift-rail-error-invalid-go-to-id-entry", entry_target_id, entry_portaldata.id })
    end

    -- 2. [优先级 中] 默认出口 (含老存档自动迁移)
    local def_id = entry_portaldata.default_exit_id

    -- 验证默认ID是否有效 (存在且还在连接列表中)
    local default_valid = false
    if def_id and targets[def_id] then
        local p = State.get_portaldata_by_id(def_id)
        if p and p.shell and p.shell.valid then
            default_valid = true
        end
    end

    -- [懒加载] 如果默认值无效/不存在，自动提拔列表中的第一个为默认
    if not default_valid then
        local first_id, _ = next(targets)
        if first_id then
            entry_portaldata.default_exit_id = first_id
            def_id = first_id
            default_valid = resolve_valid_target(entry_portaldata, def_id) ~= nil
        end
    end

    -- 3. 返回默认出口
    if default_valid then
        return resolve_valid_target(entry_portaldata, def_id)
    end

    return nil
end
-- =================================================================================
-- 【业务逻辑】尝试启动传送流程
-- =================================================================================
---@param entry_portal PortalData 入口数据 / Entry portal data
---@param exit_portal PortalData 出口数据 / Exit portal data
local function initialize_teleport_session(entry_portal, exit_portal)
    -- 1. 抢占互斥锁
    exit_portal.locking_entry_id = entry_portal.unit_number

    -- 直接把出口的物理身份证写死在记事本上
    entry_portal.locked_exit_unit_number = exit_portal.unit_number

    -- 2. 迁移车厢引用
    entry_portal.entry_car = entry_portal.waiting_car
    entry_portal.waiting_car = nil
    entry_portal.waiting_target_exit_id = nil

    -- 3. 激活传送状态
    entry_portal.state = Teleport.STATE.TELEPORTING

    -- 触发“出发”事件
    raise_departing_event(entry_portal, entry_portal.entry_car.train)
end

-- 排队逻辑处理器
---@param portaldata PortalData 传送门数据 / Portal data
local function process_waiting_logic(portaldata)
    -- 车厢无效 -> 清理并退出
    if not (portaldata.waiting_car and portaldata.waiting_car.valid) then
        portaldata.waiting_car = nil
        portaldata.waiting_target_exit_id = nil
        portaldata.state = Teleport.STATE.DORMANT
        return
    end

    -- 出口数据丢失 -> 清理并退出
    -- 使用目标选择器来寻找一个可用的出口
    local exit_portal = select_target_exit(portaldata)
    if not exit_portal then
        portaldata.waiting_car = nil
        portaldata.waiting_target_exit_id = nil
        portaldata.state = Teleport.STATE.DORMANT
        return
    end
    portaldata.waiting_target_exit_id = exit_portal.id

    -- 互斥锁繁忙 -> 退出 (等待下一帧)
    -- 规则: 锁不为空 且 锁不是我
    if exit_portal.locking_entry_id ~= nil and exit_portal.locking_entry_id ~= portaldata.unit_number then
        return
    end

    -- 通过所有检查 -> 执行初始化
    initialize_teleport_session(portaldata, exit_portal)
end

-- =================================================================================
-- 传送会话临时字段集中清理 (方案 A：保持平铺零开销，收尾统一置 nil)
-- =================================================================================
---@param exit_portaldata PortalData 出口数据 / Exit portal data
local function reset_exit_session(exit_portaldata)
    -- 注意：exit_portaldata 不维护 entry_car，避免写入无效字段
    exit_portaldata.exit_car = nil                -- 清理出口车厢引用，防止 on_tick 中的过期访问
    exit_portaldata.old_train_id = nil            -- 清理旧车ID缓存
    exit_portaldata.cached_teleport_speed = nil   -- 清理缓存速度
    exit_portaldata.cached_speed_sign = nil       -- 清理速度方向缓存
    exit_portaldata.cached_exit_drive_sign = nil  -- 清理新的出口意图方向缓存
    exit_portaldata.saved_schedule_index = nil    -- 清理时刻表索引缓存
    exit_portaldata.safe_interrupt_names = nil    -- 清理合法临时站白名单缓冲
    exit_portaldata.locking_entry_id = nil        -- 释放互斥锁,允许其他入口使用
    exit_portaldata.saved_manual_mode = nil       -- 清理手动/自动模式缓存
    exit_portaldata.cached_exit_radius = nil      -- 清除外接圆半径缓存
    exit_portaldata.cached_destination_stop = nil -- 清理缓存的目的地站点数据
    exit_portaldata.cached_intent_vector = nil    -- 清理缓存的意图向量
    exit_portaldata.expected_exit_count = nil     -- 清理出口编组预期车厢计数
    exit_portaldata.leadertrain = nil             -- 清理可能已失效的引导车残留引用
end

---@param entry_portaldata PortalData 入口数据 / Entry portal data
local function reset_entry_session(entry_portaldata)
    entry_portaldata.entry_car = nil                -- 清理入口车厢引用，防止 on_tick 中的过期访问
    entry_portaldata.exit_car = nil                 -- 清理入口侧“上一节已生成替身”标记，供下一次会话重新判定首节
    entry_portaldata.locked_exit_unit_number = nil  -- 清理物理死锁，允许下次传送重新排队选择
    entry_portaldata.gui_map = nil                  -- 清理 GUI 观看者映射表
    entry_portaldata.restored_guis = nil            -- 阅后即焚，清理恢复名单
    entry_portaldata.placement_interval = nil       -- 清理入口放置间隔缓存（process_teleport_sequence 读取入口侧）
    entry_portaldata.cached_entry_radius = nil      -- 兼容性清理旧版预缓存逻辑产生的无用字段
    entry_portaldata.last_car_name = nil            -- 阅后即焚，销毁列车类型的短时记忆
    entry_portaldata.last_car_radius = nil          -- 阅后即焚，销毁列车尺寸的短时记忆
    entry_portaldata.cached_real_station_name = nil -- 清理入口站名缓存
    entry_portaldata.entry_car_prepared = nil       -- 清理旋转重试标记
    entry_portaldata.pending_next_car = nil         -- 清理断挂重试时的下一节缓存
    entry_portaldata.pending_need_leader = nil      -- 清理首节引导车判定缓存
end

-- 核心传送逻辑
-- =================================================================================
-- 结束传送：清理状态，恢复数据
-- =================================================================================
---@param entry_portaldata PortalData 入口数据 / Entry portal data
---@param exit_portaldata PortalData 出口数据 / Exit portal data
---@param raise_arrival boolean 是否广播正常抵达事件 / Whether to raise the arrival event
local function finalize_exit_session(entry_portaldata, exit_portaldata, raise_arrival)
    -- 在销毁引导车前读取列车索引
    local final_train = nil
    local actual_index_before_cleanup = nil
    if exit_portaldata.exit_car and exit_portaldata.exit_car.valid then
        final_train = exit_portaldata.exit_car.train
        if final_train and final_train.valid then
            actual_index_before_cleanup = TeleportUtils.read_train_schedule_index(final_train)
        end
    end

    -- 销毁引导车（会导致列车对象失效并重新创建）
    local leader_destroyed = false
    if exit_portaldata.leadertrain and exit_portaldata.leadertrain.valid then
        exit_portaldata.leadertrain.destroy()
        exit_portaldata.leadertrain = nil
        leader_destroyed = true -- 标记：列车已经被物理截断
    end

    -- 仅当引导车被销毁，导致旧火车对象失效时，才重新获取！
    if leader_destroyed and exit_portaldata.exit_car and exit_portaldata.exit_car.valid then
        final_train = exit_portaldata.exit_car.train
    end

    if final_train and final_train.valid then
        -- 销毁引导车后，Factorio 可能重置新列车的时刻表指针。
        -- 在清理临时站点前恢复销毁前的索引，避免清理逻辑基于错误位置调整索引。
        if leader_destroyed and actual_index_before_cleanup then
            final_train.go_to_station(actual_index_before_cleanup)
        end

        -- 直接复用首节缓存的入口站名（改名时会同步刷新）
        local entry_station_name_final = entry_portaldata.cached_real_station_name
        local safe_set = exit_portaldata.safe_interrupt_names
        Schedule.cleanup_interrupt_garbage(final_train, entry_station_name_final, safe_set)

        -- cleanup 已经按删除后的正确索引调用了 go_to_station，读取它作为最终目标。
        -- 不能继续使用 actual_index_before_cleanup，那是清洗前记录的旧索引，
        -- 若有假站被删除导致索引位移，旧值会指向错误的下一个站点。
        local sched_after_cleanup = final_train.get_schedule()
        local final_target_index = sched_after_cleanup and sched_after_cleanup.current

        -- 使用统一函数恢复状态 (参数 true 代表同时恢复速度，必须在 cleanup 之后执行)
        TeleportUtils.restore_train_state(final_train, exit_portaldata, true, final_target_index)

        if raise_arrival then
            raise_arrived_event(entry_portaldata, exit_portaldata, final_train, entry_portaldata.restored_guis)
        end
    end

    reset_exit_session(exit_portaldata)
end

-- 正常传送结束：收尾出口列车并广播抵达事件，清理入口会话后安排入口碰撞器重建。
---@param entry_portaldata PortalData 入口数据 / Entry portal data
---@param exit_portaldata PortalData|nil 出口数据 / Exit portal data
local function finalize_sequence(entry_portaldata, exit_portaldata)
    if exit_portaldata then
        finalize_exit_session(entry_portaldata, exit_portaldata, true)
    end

    reset_entry_session(entry_portaldata)

    -- 标记需要重建入口碰撞器
    -- 我们不在这里直接创建，而是交给 on_tick 去计算正确的坐标并创建
    entry_portaldata.state = Teleport.STATE.REBUILDING
    -- 确保它在活跃列表中，这样 on_tick 才会去处理它
    add_to_active(entry_portaldata)
end

---@param entry_portaldata PortalData 入口数据 / Entry portal data
---@param exit_portaldata PortalData|nil 出口数据 / Exit portal data
local function abort_sequence(entry_portaldata, exit_portaldata)
    if exit_portaldata then
        finalize_exit_session(entry_portaldata, exit_portaldata, false)
    end

    reset_entry_session(entry_portaldata)

    if entry_portaldata.shell and entry_portaldata.shell.valid then
        entry_portaldata.state = Teleport.STATE.REBUILDING
        add_to_active(entry_portaldata)
    end
end

-- =================================================================================
-- 生成引导车 (Leader)
-- =================================================================================
--- 生成一个不可摧毁的引导车实体
---@param exit_portaldata PortalData 出口传送门数据
---@param geo table 几何设置信息
---@param force LuaForce 新车厢的阵营
local function spawn_leader_train(exit_portaldata, geo, force)
    -- 通过刚刚克隆出来的新车外接圆半径，动态推算最完美的引导车挤压距离
    local exit_radius = exit_portaldata.cached_exit_radius or 2.8
    -- 使用静态的门朝向和动态的安全距离推导向量
    local leader_offset = Math.get_dynamic_leader_offset(exit_portaldata.shell.direction, exit_radius)
    local leadertrain_pos = Util.add_offset(exit_portaldata.shell.position, leader_offset)
    local leadertrain = exit_portaldata.surface.create_entity({
        name = "rift-rail-leader-train",
        position = leadertrain_pos,
        direction = geo.direction,
        force = force,
    })
    if leadertrain then
        leadertrain.destructible = false
        exit_portaldata.leadertrain = leadertrain
        -- 引导车已接入出口编组，同步计入预期车厢总数
        exit_portaldata.expected_exit_count = (exit_portaldata.expected_exit_count or 1) + 1
    end
end

-- =================================================================================
-- 出口编组完整性校验 (防止传送途中出口车厢被拆导致裂车或幽灵引导车)
-- =================================================================================
---@param exit_portaldata PortalData 出口数据 / Exit portal data
---@return boolean intact 出口已传送编组是否完整
---@return LuaTrain|nil exit_train 完整时返回当前出口列车实例
local function is_exit_consist_intact(exit_portaldata)
    local exit_car = exit_portaldata.exit_car
    local exit_train = exit_car and exit_car.valid and exit_car.train
    if not (exit_train and exit_train.valid) then
        return false, nil
    end
    if #exit_train.carriages < (exit_portaldata.expected_exit_count or 0) then
        return false, nil
    end
    return true, exit_train
end

-- =================================================================================
-- JIT 动态半径会话级缓存获取器 (O(1) 极速命中)
-- =================================================================================
local function get_memoized_radius(portaldata, car)
    -- O(1) 极速命中同类型车厢的短时记忆
    if portaldata.last_car_name == car.name and portaldata.last_car_radius then
        return portaldata.last_car_radius
    end
    -- 缓存未命中（首节车，或更换了异形车厢类型），重新穿透引擎跨层算并更新短时记忆
    local calculated_radius = Math.get_carriage_radius(car)
    portaldata.last_car_name = car.name
    portaldata.last_car_radius = calculated_radius
    return calculated_radius
end

-- =================================================================================
-- 传送下一节车厢 (由 on_tick 驱动)
-- =================================================================================
---@param entry_portaldata PortalData 入口数据 / Entry portal data
---@param exit_portaldata PortalData 出口数据 / Exit portal data
function Teleport.process_transfer_step(entry_portaldata, exit_portaldata)
    -- 必须在 entry_portaldata.exit_car 被后续逻辑更新之前记录下来
    local is_first_car = (entry_portaldata.exit_car == nil)

    local car = entry_portaldata.entry_car
    if not (car and car.valid) then
        abort_sequence(entry_portaldata, exit_portaldata)
        return
    end

    -- 直接从缓存读取绝对世界坐标
    local spawn_pos = exit_portaldata.cached_spawn_pos
    local check_area = exit_portaldata.cached_check_area

    -- 如果前面有车 (exit_car)，说明正在传送中，不需要检查堵塞 (我们是接在它后面的)
    -- 只有当 exit_car 为空 (第一节) 时才检查堵塞
    if is_first_car then
        local count = exit_portaldata.surface.count_entities_filtered({
            area = check_area,
            type = { "locomotive", "cargo-wagon", "fluid-wagon", "artillery-wagon" },
            limit = 1,
        })
        if count > 0 then
            return
        end
    end

    -- =========================================================================
    -- 基于外接圆与重叠距离的刚体碰撞验证
    -- 用于确认出生点坐标已经安全让出空间
    -- =========================================================================
    local entry_radius = get_memoized_radius(entry_portaldata, car)
    local exit_radius = exit_portaldata.cached_exit_radius or 2.8

    if not Math.is_spawn_clear_math(spawn_pos, entry_radius, entry_portaldata.exit_car, exit_radius) then
        return -- 距离护盾未通过，等待前车驶离
    end

    -- 距离让出、准备克隆下一节前，校验出口已传送编组是否完整（防止中途被拆导致裂车）
    local exit_train = nil
    if not is_first_car then
        local exit_intact
        exit_intact, exit_train = is_exit_consist_intact(exit_portaldata)
        if not exit_intact then
            abort_sequence(entry_portaldata, exit_portaldata)
            return
        end
    end

    local geo = Math.GEOMETRY[exit_portaldata.shell.direction] or Math.GEOMETRY[0]

    -- 开始传送当前车厢
    -- 获取下一节车（若上一帧旋转断开后克隆失败，直接复用缓存的下一节）
    local next_car = entry_portaldata.pending_next_car
    if not next_car then
        next_car = car.get_connected_rolling_stock(defines.rail_direction.front)
        if next_car == car then
            next_car = nil
        end -- 防止环形误判
        if not next_car then
            next_car = car.get_connected_rolling_stock(defines.rail_direction.back)
        end
    end

    -- 保存第一节车的数据（重试同一节时不重复读取，避免断挂后 train.id 变化）
    if is_first_car and not exit_portaldata.old_train_id then
        if car.train then
            entry_portaldata.gui_map = TeleportUtils.collect_gui_watchers(car.train)
            exit_portaldata.saved_manual_mode = car.train.manual_mode                                   -- 保存手动/自动模式
            exit_portaldata.old_train_id = car.train.id                                                 -- 保存旧车ID
            exit_portaldata.saved_schedule_index = car.train.schedule and car.train.schedule.current or nil -- 保存时刻表索引
        end
        exit_portaldata.cached_teleport_speed = settings.global["rift-rail-teleport-speed"].value       -- 缓存设定中的列车速度，供 maintain_exit_speed 使用
        entry_portaldata.placement_interval = settings.global["rift-rail-placement-interval"].value     -- 缓存设定中的放置间隔，供 process_teleport_sequence 使用（入口侧读取）
    end

    -- 计算目标朝向（若上一帧已旋转到位，则直接沿用引导车判定，避免因车身已转 180° 误判方向）
    local expected_ori = nil
    local need_leader = entry_portaldata.pending_need_leader or false
    if not entry_portaldata.entry_car_prepared then
        local is_nose_in
        expected_ori, is_nose_in = Math.calculate_arrival_orientation(entry_portaldata.shell.direction, geo.direction, car.orientation)
        need_leader = is_first_car and (car.type ~= "locomotive" or not is_nose_in)
    end

    -- 在创建新车厢前，读取当前出口列车的实际索引（复用前面已校验的 exit_train）
    -- 因为 create_entity 时新车厢会立即拼接，索引会回退到1
    local index_before_spawn = nil
    if exit_train then
        index_before_spawn = TeleportUtils.read_train_schedule_index(exit_train)
    end

    -- 必须先保存旧车ID用于查表
    local old_car_id = car.unit_number

    -- =========================================================================
    -- 根据入口和出口的朝向决定使用哪种生成方式
    -- =========================================================================
    local new_car, did_rotate = Factory.spawn_next_car_intelligently(
        car,
        entry_portaldata,
        exit_portaldata,
        spawn_pos,
        geo,
        expected_ori,
        entry_portaldata.entry_car_prepared
    )

    if not new_car then
        -- 克隆失败时在 teleport 侧保住旋转标记、下一节引用与首节引导车判定，解除堵塞后可直接续传
        if did_rotate then
            entry_portaldata.entry_car_prepared = true
        end
        entry_portaldata.pending_next_car = next_car
        if is_first_car then
            entry_portaldata.pending_need_leader = need_leader
        end
        return
    end

    entry_portaldata.entry_car_prepared = nil
    entry_portaldata.pending_next_car = nil
    entry_portaldata.pending_need_leader = nil

    -- 转移时刻表与保存索引（仅首节需要读取入口站名，同时缓存供收尾清理复用）
    if is_first_car then
        local real_station_name = TeleportUtils.get_real_station_name(entry_portaldata)
        entry_portaldata.cached_real_station_name = real_station_name

        -- 1. 转移时刻表
        local safe_set = Schedule.copy_schedule(car.train, new_car.train, real_station_name, exit_portaldata.saved_schedule_index, exit_portaldata.saved_manual_mode)

        -- 2. 新旧实体物理交接完毕，触发移交事件（优先传递断挂前保存的完整旧列车ID，供 LTN/CS2 关联）
        raise_teleport_transfer_event(exit_portaldata.old_train_id or car.train.id, new_car.train, entry_portaldata.unit_number, exit_portaldata.unit_number)

        -- 3. 仅在第一节车厢拨正指针，传入护符白名单
        Schedule.snap_pointer_past_interrupt(new_car.train, real_station_name, safe_set)

        -- 备份当前无污染的真实指针，以及白名单
        if new_car.train and new_car.train.schedule then
            exit_portaldata.saved_schedule_index = new_car.train.schedule.current
        end
        exit_portaldata.safe_interrupt_names = safe_set
    end

    -- 立即恢复查看这节车厢的玩家界面
    if entry_portaldata.gui_map then
        local watchers = entry_portaldata.gui_map[old_car_id]
        if watchers then
            TeleportUtils.reopen_car_gui(watchers, new_car)

            -- 记录成功恢复的玩家和对应的新车厢
            entry_portaldata.restored_guis = entry_portaldata.restored_guis or {}
            for _, p in ipairs(watchers) do
                if p.valid then
                    table.insert(entry_portaldata.restored_guis, { player = p, entity = new_car })
                end
            end

            -- 恢复后从表中移除，释放内存
            entry_portaldata.gui_map[old_car_id] = nil
        end
    end

    -- 销毁旧车厢
    car.destroy()

    -- 更新链表指针
    entry_portaldata.exit_car = new_car               -- 记录入口侧最近生成的出口替身（用于首节判定与流程状态）
    exit_portaldata.exit_car = new_car                -- 记录出口的最前头 (用于拉动)
    exit_portaldata.expected_exit_count = (is_first_car and 0 or (exit_portaldata.expected_exit_count or 0)) + 1
    exit_portaldata.cached_exit_radius = entry_radius -- 物理数据完美接力：从入口复制准确的几何半径给出口，无需重算
    -- 准备下一节
    -- =========================================================================
    -- 引导车 (Leader) 生成逻辑：只在第一节车时生成，且不再销毁
    -- =========================================================================
    -- 1. 如果是第一节车并且需要引导车，生成引导车 (Leader)
    if need_leader then
        spawn_leader_train(exit_portaldata, geo, new_car.force)
    end

    -- =========================================================================
    -- 状态一致性维护：每次拼接后恢复索引和模式
    -- 使用创建前读取的索引（如果有），否则用 saved_schedule_index
    -- =========================================================================
    if new_car.valid then
        local merged_train = new_car.train
        if merged_train and merged_train.valid then
            -- 在每次拼接后，清空方向和目的地的双重缓存
            -- 这将强制 maintain_exit_speed 在下一帧进行完整的重新验证和计算
            exit_portaldata.cached_exit_drive_sign = nil -- 清理出口意图方向缓存
            local target_index = index_before_spawn or exit_portaldata.saved_schedule_index
            TeleportUtils.restore_train_state(merged_train, exit_portaldata, false, target_index)
        end
    end

    -- 2. 准备下一节 (简化版：只更新指针，不再生成引导车)
    if next_car and next_car.valid then
        entry_portaldata.entry_car = next_car
        -- 旧版冗余预计算 cached_entry_radius 这里已被删除，交由下周期的 get_memoized_radius 推演
        -- 旧车厢消失后，给剩下半截列车补一脚脉冲油门
        apply_entry_pulse(entry_portaldata, exit_portaldata)
        return
    end
    -- 传送结束，调用 finalize_sequence 进行收尾 (销毁引导车，恢复最终速度)
    finalize_sequence(entry_portaldata, exit_portaldata)
end

-- =================================================================================
-- 触发入口 (on_entity_died)
-- =================================================================================
---@param event EventData 碰撞器死亡事件 / Collider died event
function Teleport.on_collider_died(event)
    local entity = event.entity
    if not (entity and entity.valid) then
        return
    end

    if not (entity.unit_number and storage.collider_to_portal) then
        return
    end

    local cause = event.cause -- 撞击者
    if cause and cause.name == "rift-rail-leader-train" then
        cause.destroy()
        game.print({ "messages.rift-rail-error-destroyed-leader" })
        return -- 销毁后直接结束，不执行任何传送逻辑
    end

    -- 获取传送门 ID
    local portal_unit_number = storage.collider_to_portal[entity.unit_number]
    if not portal_unit_number then
        return
    end

    -- 立即清理字典 (人死销户，防止内存泄漏)
    storage.collider_to_portal[entity.unit_number] = nil

    -- 获取传送门数据 (直接用 unit_number 查，最快)
    local portaldata = State.get_portaldata_by_unit_number(portal_unit_number)
    if not portaldata then
        return
    end

    -- 过滤传送中产生的多余碰撞器销毁事件
    -- 传送流程由内部链表接管，不应被后续碰撞中断
    if portaldata.state == Teleport.STATE.TELEPORTING then
        return
    end

    -- 2. 尝试捕获肇事车辆
    local car = nil
    if event.cause and event.cause.train then
        car = event.cause
    end

    -- 3. 根据是否有车，决定下一步任务
    if not car then
        portaldata.state = Teleport.STATE.REBUILDING
        add_to_active(portaldata)
        return
    end
    -- 必须是入口模式
    if portaldata.mode ~= "entry" then
        portaldata.state = Teleport.STATE.REBUILDING
        add_to_active(portaldata)
        return
    end
    -- 必须配对才能传送，否则直接重建碰撞器并报错
    if not (portaldata.target_ids and next(portaldata.target_ids)) then
        portaldata.state = Teleport.STATE.REBUILDING
        add_to_active(portaldata)
        game.print({ "messages.rift-rail-error-unpaired-or-collider" })
        return
    end
    -- 不再立即传送，而是挂入等待队列
    portaldata.waiting_car = car
    portaldata.state = Teleport.STATE.QUEUED
    local preselected_exit = select_target_exit(portaldata)
    portaldata.waiting_target_exit_id = preselected_exit and preselected_exit.id or nil
    -- 4. 入队 (无论是重建、传送还是排队，都需要 tick 驱动)
    add_to_active(portaldata)
end

-- =================================================================================
-- 持续动力 (每 tick 调用)
-- =================================================================================
---@param portaldata PortalData 传送门数据 / Portal data
---@param exit_portaldata PortalData|nil 可选已查好的出口数据（同帧复用，避免重复查表）/ Optional cached exit portal data
function Teleport.maintain_exit_speed(portaldata, exit_portaldata)
    if not exit_portaldata then
        -- 直接从入口的记事本里读取锁定的出口 ID
        local exit_unit_number = portaldata.locked_exit_unit_number
        if not exit_unit_number then
            return
        end

        exit_portaldata = State.get_portaldata_by_unit_number(exit_unit_number)

        -- 检查出口是否还有效
        if not (exit_portaldata and exit_portaldata.shell and exit_portaldata.shell.valid) then
            return
        end
    end

    local car_exit = exit_portaldata.exit_car
    if not (car_exit and car_exit.valid) then
        return
    end

    local train_exit = car_exit.train
    if not (train_exit and train_exit.valid) then
        return
    end

    -- 1. 维持出口动力 (已重构为距离比对法)
    -- 直接锁定为设定速度
    -- 这是一个强制行为，确保列车不会因为传送而掉速或超速。
    -- 同时这会产生“弹射/吸入”效果，最大化吞吐量。
    local target_speed = exit_portaldata.cached_teleport_speed or settings.global["rift-rail-teleport-speed"].value

    -- 获取或计算纯物理几何的推离方向（算一次管一节）
    local phys_sign = exit_portaldata.cached_speed_sign
    if not phys_sign then
        phys_sign = Math.calculate_speed_sign(train_exit, exit_portaldata)
        exit_portaldata.cached_speed_sign = phys_sign
    end

    -- 【第一层判断：处理手动模式列车】
    if train_exit.manual_mode then
        -- 手动车直接使用缓存好的物理方向，不再每 tick 跨界调用！
        train_exit.speed = target_speed * phys_sign
        return
    end

    -- 【第二层判断：处理就绪的自动模式列车】
    if train_exit.state == defines.train_state.on_the_path then
        -- 1. 获取列车当前真正的目的地
        local current_destination = train_exit.path_end_stop

        -- 2. 【昂贵层】检查列车意图是否已改变 (玩家修改了时刻表 / 第一次生成)
        if current_destination ~= exit_portaldata.cached_destination_stop then
            exit_portaldata.cached_intent_vector = Math.get_ai_intent_vector(train_exit)
            exit_portaldata.cached_destination_stop = current_destination
            exit_portaldata.cached_exit_drive_sign = nil -- 强制重算符号
        end

        -- 3. 【廉价层】执行极速符号计算
        local required_sign = exit_portaldata.cached_exit_drive_sign
        if not required_sign then
            -- 仅在缓存为空时 (首次、每次拼接后、或时刻表改变后) 执行简单的点积
            required_sign = Math.calculate_sign_from_intent(train_exit, exit_portaldata.cached_intent_vector, exit_portaldata)
            exit_portaldata.cached_exit_drive_sign = required_sign
        end

        -- 4. 施加速度
        train_exit.speed = target_speed * required_sign
        return
    end
end
-- =================================================================================
-- 【独立任务】处理碰撞器重建
-- =================================================================================
---@param portaldata PortalData 传送门数据
local function process_rebuild_collider(portaldata)
    if not (portaldata.shell and portaldata.shell.valid) then
        return
    end

    -- 1. 查表获取偏移
    local geo = Math.GEOMETRY[portaldata.shell.direction] or Math.GEOMETRY[0]

    -- 2. 计算绝对坐标
    local final_pos = Util.add_offset(portaldata.shell.position, geo.collider_offset)

    -- 3. 创建实体碰撞器
    local new_collider = portaldata.surface.create_entity({
        name = "rift-rail-collider",
        position = final_pos,
        force = portaldata.shell.force,
    })

    if not portaldata.children then
        portaldata.children = {}
    end

    -- 4. 将新碰撞器同步回 children 列表
    if new_collider and portaldata.children then
        if new_collider.unit_number then
            storage.collider_to_portal[new_collider.unit_number] = portaldata.unit_number
        end

        -- 清理旧引用 (倒序)
        for i = #portaldata.children, 1, -1 do
            local child_data = portaldata.children[i]
            if child_data and child_data.entity and (not child_data.entity.valid or child_data.entity.name == "rift-rail-collider") then
                table.remove(portaldata.children, i)
            end
        end

        -- 注册新引用
        table.insert(portaldata.children, {
            entity = new_collider,
            relative_pos = geo.collider_offset, -- 直接复用查表结果
        })
    end

    -- 5. 标记完成
    portaldata.state = Teleport.STATE.DORMANT
end

-- =================================================================================
-- 【独立任务】处理传送序列步进
-- =================================================================================
---@param portaldata PortalData 传送门数据 / Portal data
---@param tick integer 当前tick / Current tick
---@return PortalData|nil exit_portaldata 若本帧已解析有效出口则返回，供同帧后续复用
local function process_teleport_sequence(portaldata, tick)
    -- 频率控制从游戏设置中读取间隔值
    local interval = portaldata.placement_interval or settings.global["rift-rail-placement-interval"].value
    -- 只有当间隔大于1时，才启用频率控制，以获得最佳性能
    if interval > 1 and tick % interval ~= portaldata.unit_number % interval then
        return nil
    end

    if portaldata.entry_car then
        -- 直接通过物理 ID 拿数据
        local exit_unit_number = portaldata.locked_exit_unit_number
        local exit_portaldata = nil

        if exit_unit_number then
            exit_portaldata = State.get_portaldata_by_unit_number(exit_unit_number)
        end

        -- 如果在传送中途，出口实体没了
        if not (exit_portaldata and exit_portaldata.shell and exit_portaldata.shell.valid) then
            -- 强行中断，清理现场，把剩下的车厢留在入口
            -- 注意，这里 exit_portaldata 可能是 nil，abort_sequence 会安全处理
            abort_sequence(portaldata, exit_portaldata)
            return nil
        end

        -- 还有车厢，且出口安全，继续传送
        Teleport.process_transfer_step(portaldata, exit_portaldata)
        return exit_portaldata
    end
    return nil
end
-- =================================================================================
-- 专门用于清理出口互斥锁的辅助函数
-- =================================================================================
--- 释放死锁保护期间占用的出口记录
---@param portaldata PortalData 入口层传送门数据
local function release_exit_lock(portaldata)
    local exit_id = portaldata.locked_exit_unit_number
    local exit_portal = exit_id and State.get_portaldata_by_unit_number(exit_id)
    if exit_portal and exit_portal.locking_entry_id == portaldata.unit_number then
        exit_portal.locking_entry_id = nil
    end
    portaldata.locked_exit_unit_number = nil
end

-- =================================================================================
-- 单个活动传送门的处理 (供 GC 和任务调度使用)
-- =================================================================================
--- 独立处理每个活跃的传送门，消除 else 层级
-- 正常状态流：碰撞器触发 -> QUEUED -> TELEPORTING（逐节传送） -> REBUILDING -> DORMANT。
-- 传送中止时清理可用的出口会话；入口仍有效时重建碰撞器，否则移出活跃列表。
---@param portaldata PortalData 当前迭代的传送门数据
---@param list table 活跃传送门列表 storage.active_teleporter_list
---@param i integer 当前传送门在列表中的索引（倒序剔除用）
---@param tick integer 当前游戏 tick
local function process_active_portal(portaldata, list, i, tick)
    -- 顶层判断：数据无效直接清理
    if not (portaldata and portaldata.shell and portaldata.shell.valid) then
        if portaldata and portaldata.unit_number then
            if portaldata.state == Teleport.STATE.TELEPORTING then
                local exit_unit_number = portaldata.locked_exit_unit_number
                local exit_portaldata = exit_unit_number and State.get_portaldata_by_unit_number(exit_unit_number)
                if exit_portaldata and exit_portaldata.locking_entry_id ~= portaldata.unit_number then
                    exit_portaldata = nil
                end
                abort_sequence(portaldata, exit_portaldata)
            else
                release_exit_lock(portaldata)
            end
            storage.active_teleporters[portaldata.unit_number] = nil
        end
        table.remove(list, i)
        return
    end

    -- === 任务调度区 ===
    local state = portaldata.state

    if state == Teleport.STATE.REBUILDING then
        -- 1. 重建碰撞器任务
        process_rebuild_collider(portaldata)
    end

    if state == Teleport.STATE.TELEPORTING then
        -- 2. 传送任务
        local exit_portaldata = process_teleport_sequence(portaldata, tick)
        -- 动力同步需持续进行 (再次检查状态防止序列刚结束)
        if portaldata.state == Teleport.STATE.TELEPORTING then
            Teleport.maintain_exit_speed(portaldata, exit_portaldata)
        end
    end

    if state == Teleport.STATE.QUEUED then
        -- 3. 排队任务
        process_waiting_logic(portaldata)
    end

    -- 4. 垃圾回收 (GC)
    -- 如果所有任务都空闲，移出活跃列表
    if portaldata.state == Teleport.STATE.DORMANT then
        storage.active_teleporters[portaldata.unit_number] = nil
        table.remove(list, i)
    end
end

-- =================================================================================
-- Tick 调度 (GC 优化版)
-- =================================================================================
--- 判断当前是否仍有活跃传送任务。
--- 用于 control.lua 动态开关 on_tick 注册，避免空转轮询。
---@return boolean has_work 是否存在活跃任务
function Teleport.has_active_work()
    if not storage then
        return false
    end
    local list = storage.active_teleporter_list
    return list ~= nil and #list > 0
end

---@param event EventData tick事件 / Tick event
---@return boolean has_work 当前 tick 处理后是否仍有活跃任务
function Teleport.on_tick(event)
    local list = storage.active_teleporter_list
    if not list or #list == 0 then
        return false
    end

    for i = #list, 1, -1 do
        process_active_portal(list[i], list, i, event.tick)
    end

    return #list > 0
end

return Teleport
