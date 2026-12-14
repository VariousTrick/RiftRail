-- scripts/teleport_system/teleport_utils.lua
-- 【Rift Rail - 传送辅助工具模块】
-- 功能：管理传送过程中涉及 GUI 刷新、列车时刻表读写、状态恢复等低频辅助逻辑
-- 说明：函数均属于低频调用路径（每节车厢完成克隆时触发一次），不在 on_tick 热路径中

---@diagnostic disable: need-check-nil
local TeleportUtils = {}

-- =================================================================================
-- 依赖注入
-- =================================================================================
---@type table
local Math = nil
---@type StateModule
local State = nil

function TeleportUtils.init(deps)
    Math  = deps.Math
    State = deps.State
end

-- =================================================================================
-- 统一列车时刻表索引读取函数（直接读取真实指针）
-- =================================================================================
---@param train LuaTrain 要读取的列车 / The train to read
---@return integer|nil 当前时刻表索引 / Current schedule index
function TeleportUtils.read_train_schedule_index(train)
    if not (train and train.valid) then
        return nil
    end

    local schedule = train.schedule
    if not schedule then
        return nil
    end

    local records = schedule.records
    if not records then
        return nil
    end

    local current = schedule.current
    if not current then
        return nil
    end

    if type(records) ~= "table" or #records == 0 then
        return nil
    end

    if type(current) ~= "number" or current < 1 or current > #records then
        return nil
    end

    return current
end


-- =================================================================================
-- 辅助函数：从子实体中获取真实的车站名称 (带图标)
-- =================================================================================
---@param portaldata PortalData 传送门数据 / Portal data
---@return string 真实车站名称 / Real station name
function TeleportUtils.get_real_station_name(portaldata)
    local station = State.get_station(portaldata)
    if station then
        return station.backer_name
    end
    return portaldata.name
end

-- =================================================================================
-- 精准记录查看具体车厢的玩家（映射表模式）
-- =================================================================================
---@param train LuaTrain 要查找的列车 / The train to search
---@return table|nil 车厢ID到玩家列表映射 / Map<UnitNumber, Player[]>  { [carriage ID] = {PlayerA, PlayerB} }
function TeleportUtils.collect_gui_watchers(train)
    local map = {}

    if not settings.global["rift-rail-train-gui-track"].value then
        return nil
    end

    if not (train and train.valid) then
        return nil
    end

    for _, p in pairs(game.connected_players) do
        local opened = p.opened
        if opened and opened.valid and opened.object_name == "LuaEntity" then
            if opened.train == train then
                local uid = opened.unit_number
                if not map[uid] then
                    map[uid] = {}
                end
                table.insert(map[uid], p)
            end
        end
    end

    if next(map) == nil then
        return nil
    end

    return map
end

-- =================================================================================
-- 精准恢复 GUI 到指定车厢实体（仅恢复当前仍在查看旧车厢的玩家）
-- =================================================================================
---@param watchers LuaPlayer[] 玩家对象列表 / List of player objects
---@param old_entity LuaEntity 旧车厢实体 / Old carriage entity
---@param new_entity LuaEntity 新生成的车厢实体 / Newly created carriage entity
---@param restored_guis table|nil 已恢复列表，用于追加 { player, entity }
---@return table|nil restored_guis
function TeleportUtils.reopen_car_gui(watchers, old_entity, new_entity, restored_guis)
    if not (watchers and new_entity and new_entity.valid) then
        return restored_guis
    end

    for _, p in ipairs(watchers) do
        if p.valid and p.opened == old_entity then
            p.opened = new_entity
            restored_guis = restored_guis or {}
            table.insert(restored_guis, { player = p, entity = new_entity })
        end
    end

    return restored_guis
end

-- =================================================================================
-- 统一列车状态恢复函数
-- =================================================================================
---@param train LuaTrain 要恢复的列车 / Train to restore
---@param portaldata PortalData 传送门数据 / Portal data
---@param apply_speed boolean 是否恢复速度 / Whether to restore speed
---@param preferred_index integer|nil 优先恢复索引 / Preferred index
function TeleportUtils.restore_train_state(train, portaldata, apply_speed, preferred_index)
    if not (train and train.valid) then
        return
    end

    local index_to_restore = preferred_index or portaldata.saved_schedule_index
    if index_to_restore then
        train.go_to_station(index_to_restore)
    end

    train.manual_mode = portaldata.saved_manual_mode

    if apply_speed then
        local speed_mag = portaldata.cached_teleport_speed
        local sign = Math.calculate_speed_sign(train, portaldata)
        train.speed = speed_mag * sign
    end
end

return TeleportUtils
