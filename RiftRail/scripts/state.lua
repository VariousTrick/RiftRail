-- scripts/state.lua
-- 功能：提供数据查询接口，封装对 storage.rift_rails 的访问
-- 修复：支持通过自定义 ID (1, 2, 3) 查找数据

local State = {}

-- ============================================================================
-- 存储初始化与补全 (声明式根表清单)
-- ============================================================================

local function empty_table()
    return {}
end

-- 表型根键：新档与旧档都应是全新空表，旧档缺失（含 false）时补齐。
local function table_entry(key, factory)
    factory = factory or empty_table
    return {
        key = key,
        new_game = factory,
        legacy = factory,
        legacy_falsy = true,
    }
end

-- 标量/标记根键：分别声明新档值与旧档补丁值。
local function value_entry(key, new_game_value, legacy_value, legacy_falsy)
    return {
        key = key,
        new_game = function()
            return new_game_value
        end,
        legacy = function()
            return legacy_value
        end,
        legacy_falsy = legacy_falsy,
    }
end

-- 唯一真理清单：新增根键只改这里，setup 与 patch 会自动保持一致。
-- 顺序数组用于保证初始化顺序确定，不依赖 pairs 的哈希顺序。
local ROOT_STORAGE_SCHEMA = {
    table_entry("rift_rails"),
    value_entry("next_rift_id", 1, 1, true),
    table_entry("rift_rail_id_map"),

    table_entry("collider_to_portal"),
    table_entry("collider_map"),
    table_entry("destroy_registrations"),
    table_entry("portal_destroy_registrations"),
    table_entry("active_teleporter_list"),
    table_entry("active_teleporters"),
    table_entry("rift_rail_preview_renders"),
    table_entry("rift_rail_player_settings"),

    -- LTN 兼容数据
    table_entry("rift_rail_ltn_routing_table"),
    table_entry("rr_ltn_pools"),
    table_entry("ltn_stops"),

    -- CS2 兼容数据
    table_entry("rr_cs2_handoff_by_old_train_id"),
    table_entry("rr_cs2_old_train_by_delivery_id"),
    table_entry("rr_cs2_route_cache", function()
        return { by_surface = {} }
    end),
    value_entry("rr_cs2_route_cache_dirty", true, true),
    value_entry("rift_rail_cs2_topology_id", nil, nil),

    -- 生命周期标记：新档视为已完成，旧档视为未迁移
    value_entry("collider_migration_done", true, false),
    value_entry("rift_rail_teleport_cache_calculated", true, false),
    value_entry("rift_rail_cs2_toggle_migrated", true, false),
    value_entry("rift_rail_cybersyn_fully_purged", true, false),
    value_entry("rift_rail_ltn_remote_purged", true, false),
    value_entry("rift_rail_ltn_table_migrated", true, false),
    value_entry("portal_stats_migrated", true, false),
    value_entry("destroy_tracking_v3_migrated", true, false),
    value_entry("rift_rail_cs2_retopologized_v1", true, false),
}

-- 加载期自检：防止清单里重复声明同一个根键。
local ROOT_STORAGE_KEYS = {}
for _, entry in ipairs(ROOT_STORAGE_SCHEMA) do
    if ROOT_STORAGE_KEYS[entry.key] then
        error("根表清单存在重复键: " .. entry.key)
    end
    ROOT_STORAGE_KEYS[entry.key] = true
end

local function apply_root_storage_schema(use_new_game_defaults)
    for _, entry in ipairs(ROOT_STORAGE_SCHEMA) do
        local current = storage[entry.key]
        local missing
        if entry.legacy_falsy then
            missing = not current
        else
            missing = current == nil
        end

        if use_new_game_defaults or missing then
            local factory = use_new_game_defaults and entry.new_game or entry.legacy
            storage[entry.key] = factory()
        end
    end
end

--- [阶段一：创世手册]
--- 仅在 script.on_init (新开档) 时调用一次。
--- 按总表为所有根键赋新档默认值。
function State.setup_new_game()
    apply_root_storage_schema(true)
end

--- [阶段二：老兵补丁]
--- 仅在 script.on_configuration_changed (配置/版本变更) 时调用。
--- 按总表补齐旧存档缺失的根键，并保留已存在的值。
function State.patch_missing_root_tables()
    apply_root_storage_schema(false)
end

--- 清理旧版销毁追踪迁移遗留状态，为 v3 显式 registration_number 映射重建让路。
--- 仅在 on_configuration_changed 中调用。
function State.reset_legacy_destroy_tracking_state()
    if storage.destroy_tracking_v3_migrated then
        return
    end

    storage.destroy_registrations = {}
    storage.portal_destroy_registrations = {}
end

-- ============================================================================
-- 【性能重构】: 现在使用 id_map 缓存进行 O(1) 查询
function State.get_portaldata_by_id(target_id)
    if not (storage.rift_rails and storage.rift_rail_id_map and target_id) then
        return nil
    end

    -- 1. 从缓存中快速获取 unit_number
    local unit_number = storage.rift_rail_id_map[target_id]

    -- 2. 如果缓存命中，直接返回数据
    if unit_number then
        return storage.rift_rails[unit_number]
    end

    -- 3. [保底逻辑] 如果缓存未命中 (理论上不应发生)，则遍历查找一次
    for _, portaldata in pairs(storage.rift_rails) do
        if portaldata.id == target_id then
            -- 找到后，重建缓存
            storage.rift_rail_id_map[target_id] = portaldata.unit_number
            return portaldata
        end
    end

    return nil
end

-- 通过 实体单元编号 (Unit Number) 获取数据 (内部快速查找)
function State.get_portaldata_by_unit_number(unit_number)
    if storage.rift_rails and unit_number then
        return storage.rift_rails[unit_number]
    end
    return nil
end

-- 通过实体获取数据
function State.get_portaldata(entity)
    if not entity then
        return nil
    end

    -- 如果传入的本身就是 portaldata 表
    if type(entity) == "table" and entity.unit_number and storage.rift_rails and storage.rift_rails[entity.unit_number] then
        return storage.rift_rails[entity.unit_number]
    end

    if not ((type(entity) == "userdata" or type(entity) == "table") and entity.valid) then
        return nil
    end

    -- 如果直接是主体
    if entity.name == "rift-rail-entity" then
        return State.get_portaldata_by_unit_number(entity.unit_number)
    end

    -- 如果是 GUI 核心 (rift-rail-core)
    if entity.name == "rift-rail-core" then
        -- 1. 尝试位置匹配 (最快)
        local surface = entity.surface
        local pos = entity.position
        local shells = surface.find_entities_filtered({
            name = "rift-rail-entity",
            position = pos,
            radius = 0.5, --稍微放宽一点半径防止浮点误差
        })
        if shells and shells[1] and shells[1].valid then
            return State.get_portaldata_by_unit_number(shells[1].unit_number)
        end
    end

    -- 如果以上快速查找都失败，则遍历所有 portaldata 的 children 列表
    -- 这是查找任何子实体 (如 station, signal, rail 等) 的最终保底方案
    if storage.rift_rails then
        for unit_num, data in pairs(storage.rift_rails) do
            if data.children then
                for _, child_data in pairs(data.children) do
                    if child_data.entity == entity then
                        -- 找到了！返回它所属的父级 portaldata
                        return data
                    end
                end
            end
        end
    end

    return nil
end

-- 获取所有数据 (用于下拉列表)
function State.get_all_portaldatas()
    return storage.rift_rails or {}
end

-- 从 portaldata.children 中按名称查找第一个有效的子实体
function State.find_child_entity(portaldata, name_to_find)
    if not (portaldata and portaldata.children) then
        return nil
    end
    for _, child_data in pairs(portaldata.children) do
        local entity = child_data.entity
        if entity and entity.valid and entity.name == name_to_find then
            return entity
        end
    end
    return nil
end

-- 从 portaldata 中获取内部车站实体（rift-rail-station）
function State.get_station(portaldata)
    return State.find_child_entity(portaldata, "rift-rail-station")
end

return State
