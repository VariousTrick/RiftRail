---@meta

-- 开发期模块接口注解（仅供 LuaLS 使用，不参与运行时）

---@class GuiModule
---@field init fun(dependencies: GuiDeps)
---@field build_or_update fun(player: LuaPlayer, entity: LuaEntity)
---@field handle_opened fun(event: EventData.on_gui_opened)

---@class LtnModule
---@field init fun(dependencies: CompatDeps)
---@field on_portal_mode_changed fun(portaldata: PortalData, old_mode: string)|nil
---@field on_portal_destroyed fun(portaldata: PortalData)|nil
---@field update_connection fun(source: PortalData, target: PortalData)|nil
---@field update_station_name_in_routes fun(unit_number: uint, station_name: string)|nil
---@field on_stops_updated fun(event: table)|nil
---@field on_dispatcher_updated fun(event: table)|nil
---@field on_train_teleport_transfer fun(event: table)|nil
---@field purge_legacy_connections fun()|nil
---@field rebuild_routing_table_from_storage fun()|nil

---@class StateModule
---@field setup_new_game fun()
---@field patch_missing_root_tables fun()
---@field ensure_storage fun()
---@field get_portaldata_by_id fun(target_id: integer): PortalData|nil
---@field get_portaldata_by_unit_number fun(unit_number: uint): PortalData|nil
---@field get_portaldata fun(entity: LuaEntity): PortalData|nil
---@field get_all_portaldatas fun(): table<uint, PortalData>
---@field find_child_entity fun(portaldata: PortalData, name_to_find: string): LuaEntity|nil
---@field get_station fun(portaldata: PortalData): LuaEntity|nil
---@field reset_legacy_destroy_tracking_state fun()

---@class UtilModule
---@field init fun(deps: table)
---@field add_offset fun(base: Position, offset: Position): Position
---@field position_in_rect fun(rect: BoundingBox, pos: Position): boolean
---@field get_rolling_stock_train_id fun(rolling_stock: LuaEntity): uint|nil
---@field clone_inventory_contents fun(source_inv: LuaInventory, destination_inv: LuaInventory)
---@field clone_burner_state fun(source_entity: LuaEntity, destination_entity: LuaEntity)
---@field clone_all_inventories fun(old_entity: LuaEntity, new_entity: LuaEntity)
---@field clone_fluid_contents fun(old_entity: LuaEntity, new_entity: LuaEntity)
---@field clone_grid fun(old_entity: LuaEntity, new_entity: LuaEntity)
---@field signal_to_richtext fun(signal_id: SignalID): string
---@field is_richtext_icon_type fun(kind: string|nil): boolean
---@field richtext_to_img fun(text: string|nil): string
---@field build_portal_display_name fun(portaldata: PortalData|nil, as_img: boolean|nil): string
---@field format_duration fun(ticks: number): string
---@field rebuild_all_colliders fun()
---@field calculate_teleport_cache fun(position: Position, direction: defines.direction): Position, BoundingBox

---@class LogicModule
---@field init fun(deps: LogicDeps)
---@field can_teleport_player fun(player: LuaPlayer|nil): boolean
---@field refresh_station_limit fun(portaldata: PortalData)
---@field update_name fun(player_index: uint, portal_id: integer, new_string: string)
---@field set_mode fun(player_index: uint|nil, portal_id: integer, mode: string, skip_sync: boolean|nil)
---@field pair_portals fun(player_index: uint, source_id: integer, target_id: integer)
---@field unpair_portals fun(player_index: uint|nil, portal_id: integer)
---@field open_remote_view_by_target fun(player_index: uint, target_id: integer)
---@field set_ltn_enabled fun(player_index: uint, portal_id: integer, enabled: boolean)
---@field teleport_player fun(player_index: uint, portal_id: integer)
---@field unpair_all_from_exit fun(player_index: uint, portal_id: integer)
---@field unpair_portals_specific fun(player_index: uint|nil, source_id: integer, target_id: integer)
---@field set_default_exit fun(player_index: uint, entry_unit_number: uint, target_exit_id: integer)
---@field on_entity_renamed fun(event: EventData)
---@field set_cs2_enabled fun(player_index: uint, portal_id: integer, enabled: boolean)
---@field get_paired_portals fun(portal_or_id: any): table|nil
---@field print_paired_portals fun(portal_or_id: any, player: LuaPlayer|nil)

---@class ScheduleModule
---@field copy_schedule fun(old_train: LuaTrain, new_train: LuaTrain, station_name: string, saved_index: integer|nil, saved_manual_mode: boolean|nil): table<string, boolean>|nil
---@field snap_pointer_past_interrupt fun(train: LuaTrain, entry_station_name: string, safe_set: table<string, boolean>|nil): boolean
---@field cleanup_interrupt_garbage fun(train: LuaTrain, entry_station_name: string, safe_set: table<string, boolean>|nil): boolean

---@class AwCompatModule
---@field on_car_replaced fun(old_car: LuaEntity, new_car: LuaEntity)|nil

---@class LtnCompatModule
---@field on_teleport_end fun(train: LuaTrain, old_train_id: uint|nil)|nil

---@class BuilderModule
---@field rebuild_all_colliders fun()

---@class Cs2CompatModule
---@field init fun(dependencies: CompatDeps)
---@field on_topology_changed fun()|nil
---@field on_portal_cs2_toggle fun(portal_id: integer)|nil
---@field get_one_way_pairs_for_portal fun(portal_id: integer): table

---@class StatsModule
---@field init fun(dependencies: StatsDeps)
---@field on_train_arrived fun(event: table)
---@field record_logistics_delivery fun(network_prefix: string, entry_unit_number: uint|nil, exit_unit_number: uint|nil)

---@class FlibUtilTable
---@field deepcopy fun<T>(value: T): T

---@class FlibUtil
---@field table FlibUtilTable

---@class GuiDeps
---@field State StateModule
---@field Util UtilModule
---@field Logic LogicModule

---@class StatsDeps
---@field State StateModule

---@class CompatDeps
---@field State StateModule
---@field Stats StatsModule

---@class BuilderDeps
---@field flib_util FlibUtil
---@field State StateModule
---@field Logic LogicModule
---@field Util UtilModule

---@class TeleportDeps
---@field State StateModule
---@field Util UtilModule
---@field Schedule ScheduleModule
---@field LtnCompat LtnCompatModule|nil
---@field AwCompat AwCompatModule|nil
---@field log_debug fun(msg: string)|nil
---@field Events table|nil

---@class LogicDeps
---@field State StateModule
---@field GUI GuiModule
---@field LTN LtnModule|nil
---@field CS2 Cs2CompatModule|nil
---@field Notifier table|nil
---@field log_debug fun(msg: string)|nil
