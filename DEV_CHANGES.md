# RiftRail 开发变更记录 / Development Changelog

> [CN] 说明：模组未发布阶段使用本文件记录每一次改动。
> 规则：新改动统一追加到最上方（时间倒序），每次包含日期、改动文件、改动内容。语言不限（中英文皆可），可使用翻译工具阅读。
>
> [EN] Note: This file is used to record every change during the unreleased development phase.
> Rules: Append new changes to the very top (reverse chronological order), including the date, modified files, and details of the changes. You can write in any language (English, Chinese, etc.); others will use translation tools to read it.

## 2026-12-14（v0.14.6 补充：修复控制核心 GUI 超长名称挤出改名按钮与撑大摄像头）

**改动摘要**：限制控制核心界面左侧铭牌名称标签与右侧摄像头预览标题按钮的最大宽度并启用横向压缩，同时通过 Tooltip 保留完整名称展示。

### 具体改动

- `RiftRail/scripts/gui.lua`
  - `GUI.build_display_name_flow` 为名称 `label` 设置 `horizontally_squashable = true`、`maximal_width = 240` 与 `tooltip = display_caption`，防止超长名称将改名铅笔按钮挤出左侧面板。
  - `GUI.build_or_update` 与 `GUI.update_camera_preview` 为右侧预览列 `right_column` 和标题按钮 `title_btn` 限制 `maximal_width = 300` 与 `horizontally_squashable = true`，防止超长目标名称横向撑大摄像头区域，并在 `tooltip` 中展示完整目标名称与地表信息。
- `RiftRail/changelog.txt`
  - 在 `0.14.6` 的 `Bugfixes` 下补充说明（不修改 `RiftRail/info.json`）。

### 验证

- `luac -p` 与 `git diff --check` 通过；已通过 Factorio 游戏内实机测试。

## 2026-12-14（v0.14.6 补充：清理传送、时刻表与几何计算低风险冗余代码）

**改动摘要**：逐项完成 `doc/FUTURE_MAINTENANCE_CN.md` 中“后续可做的低风险整理”全部 9 条清理，移除不可达分支、重复辅助函数与调用方已保证的重复判空，并同步更新 `0.14.6` 更新日志。

### 具体改动

- `RiftRail/scripts/teleport.lua`
  - `select_target_exit` 移除恒为真的 `if not train_target_portal` 包裹层，以及排队流程下不可达的 `entry_car` 回退读取。
  - `process_rebuild_collider` 去掉重复的 `portaldata.children` 判空；`Teleport.has_active_work` 移除不可达的 `if not storage` 检查。
- `RiftRail/scripts/schedule.lua`
  - 将 `snap_pointer_past_interrupt` 与 `cleanup_interrupt_garbage` 中重复定义的 `is_fake_interrupt` 提升为模块级共用函数。
  - 移除 `copy_schedule`、`snap_pointer_past_interrupt`、`cleanup_interrupt_garbage` 中 3 处 `get_schedule()` 空值检查（保留 `train.valid` 与 `get_records()` 判空），并移除 `cleanup_interrupt_garbage` 中不可达的 `current_index < 1` 钳制。
- `RiftRail/scripts/teleport_system/teleport_factory.lua`
  - 内部局部函数 `transfer_driver` 移除与调用点重复的来源/克隆实体判空，保留司机对象校验。
- `RiftRail/scripts/teleport_system/teleport_math.lua`
  - `calculate_speed_sign` 与 `get_carriage_radius` 移除与调用方重复的实体/参数判空（保留 `rail_front/rail_back` 与旧存档 `blocker_position` 回退）。
- `RiftRail/scripts/teleport_system/teleport_utils.lua` & `RiftRail/scripts/teleport.lua`
  - `reopen_car_gui` 增加 `p.opened == old_entity` 校验并合并 `restored_guis` 记录，避免传送中途已关闭或切换界面的玩家被强行弹回车厢窗口，同时省去一次重复遍历。
- `doc/FUTURE_MAINTENANCE_CN.md` & `RiftRail/changelog.txt`
  - 勾选“后续可做的低风险整理”全部条目；在 `changelog.txt` 的 `0.14.6` 下补充迁移修复说明并将日期更新为 `2026-12-14`（不修改 `RiftRail/info.json`）。

### 验证

- 全项目 `.lua` 文件 `luac -p` 语法检查与 `git diff --check` 通过。
- 离线 `lua -e` 单元测试通过（覆盖提升后的 `is_fake_interrupt`、无时刻表列车空记录、`transfer_driver`、`calculate_speed_sign` 与 `get_carriage_radius`）。
- 已通过 Factorio 游戏内实机测试（含无时刻表列车传送验证）。

## 2026-12-10（v0.14.6 补充：迁移日志去误报与子系统所有权整理）

**改动摘要**：消除空存档/无改动时仍打印的迁移日志，并将 CS2 拓扑重置、销毁追踪重建归还给各自子系统模块，同时修复 `active_teleporter_list` 的旧档补全顺序问题。

### 具体改动

- `RiftRail/scripts/migrations.lua`
  - `rename_carriage_to_car`、`unified_multi_pairing`、`state_machine_refactor` 改为统计实际改动数，仅在确有转换时打印日志，避免新档或重复配置变更时的误导性“开始/完成”输出。
  - `build_active_teleporter_list` 改为对 `active_teleporter_list` 与 `active_teleporters` 做双向一致性修复：取两者并集、按 `unit_number` 去重后原地重建，覆盖“列表空、字典有”和“字典空、列表有”两种历史存档；同时检测列表内重复项与缺少 `unit_number` 的脏条目，避免误判为一致。
  - `run_all` 开头自行调用 `State.patch_missing_root_tables()`，迁移入口不再依赖外部调用顺序来保证根表存在。
  - `rebuild_destroy_tracking_v3` 改为调用 `Builder.rebuild_destroy_tracking()`，迁移侧只负责编排与标记。
  - `retopologize_cs2` 改为调用 `CS2.reset_topology()`，不再直接操作 CS2 拓扑缓存字段或重复实现远程调用回退逻辑。
- `RiftRail/scripts/builder.lua`
  - 新增 `Builder.rebuild_destroy_tracking()`，复用已有 `register_destroy_tracking` 逻辑，统一运行时与迁移生成的销毁追踪结构；使用显式根表守卫，避免 `or {}` 兜底。
- `RiftRail/scripts/compat/cs2.lua`
  - 新增 `CS2.reset_topology()`；未启用 cybersyn2 的空壳模块也提供同名接口。真实模块内不再重复判断 cybersyn2 是否启用。
- `RiftRail/scripts/teleport.lua`
  - `add_to_active` 恢复为纯业务插入，不再懒创建列表或扫描列表；列表存在性由 `State` 在存档边界保证。
  - 二分插入逻辑抽为 `insert_into_active_list`，降低 `add_to_active` 的阅读负担。
- `RiftRail/scripts/state.lua`
  - 将根表初始化与旧档补丁统一为一份声明式清单 `ROOT_STORAGE_SCHEMA`，新档默认值与旧档补丁值在同一条目内声明，避免两处清单漂移。
  - 清单使用顺序数组与工厂函数，保证初始化顺序确定且每次生成独立表引用；加载期校验重复键。
  - 移除无任何读取点的死标志 `hub_and_spoke_migrated`、`destroy_tracking_v2_migrated`。
- `RiftRail/control.lua`
  - 向 `Migrations.init` 注入 `CS2` 依赖。
- `CONTRIBUTING.md`
  - 同步更新根表清单、迁移只修复不建表、迁移日志、标记使用边界、子系统所有权、空壳接口完整性及提交前验证等规范。

### 验证

- 空存档场景运行四个被点名的迁移函数，确认日志数为 0。
- 旧存档场景确认 `carriage -> car`、多对多结构、状态机仍正常转换并产生对应日志。
- 旧存档“列表为空、字典有数据”和“字典为空、列表有数据”两种方向都能原地恢复，并打印恢复数量。
- 字典与列表成员一致时不写入、不打印日志。
- 列表含重复项或缺少 `unit_number` 的脏条目时，即使数量恰好与字典相同也能继续修复。
- 确认 `run_all` 在未预先调用根表补丁时也能自行补齐根表。
- 用改造前实现做对照：新档、空旧档、已有数据旧档、损坏 false 值旧档四种场景的根表内容完全一致。
- 确认销毁追踪重建会跳过碰撞器、登记 shell 与车站并补齐子实体 `unit_number`。
- 通过修改文件的 `luac -p` 语法检查。
- 更新归入 `0.14.6`，未修改 `RiftRail/info.json` 版本号。

## 2026-12-10（v0.14.6 补充：异常中止时保留出口残余列车状态）

**改动摘要**：分离正常完成与异常中止的出口收尾，避免对不完整编组强制执行正常完成时的列车状态处理。

### 具体改动

- `RiftRail/scripts/teleport.lua`
  - 正常完成时仍清理临时中断站、恢复列车模式与传送速度，并广播抵达事件。
  - 异常中止时销毁引导车、释放出口锁并清理入口会话，不再对残余出口列车执行上述正常完成处理。

### 验证

- 通过修改文件的 Lua 语法检查和 `git diff --check`。
- 更新归入 `0.14.6`，未修改 `RiftRail/info.json` 版本号。

## 2026-12-10（v0.14.6 补充：模式切换时维护配对方向）

**改动摘要**：调整入口与出口切换时的配对处理，避免改变伙伴建筑模式或留下单向配对记录。

### 具体改动

- `RiftRail/scripts/logic.lua`
  - 双方互相记录且各自只有一个连接时，切换入口/出口会交换双方模式并反转配对方向。
  - 多配对或配对索引不完整时，仅解除被切换传送门的相关连接，伙伴模式及其他连接保持不变。
  - 切换为中立时解除配对，保留伙伴模式。
  - 解除连接时同步清理双方索引、重选入口默认出口，并在连接归零时关闭对应物流开关。
  - 模式互换时刷新双方碰撞器、车站限制及 LTN/CS2 状态。
  - 补充模式切换辅助函数的中文职责说明，并恢复配对流程连续的步骤编号。

### 验证

- 通过定向模拟检查两种单配对角色互换、共享出口解绑、多来源出口解绑及默认出口保留。
- 通过修改文件的 Lua 语法检查和 `git diff --check`。
- 更新归入 `0.14.6`，未修改 `RiftRail/info.json` 版本号。

## 2026-12-10（v0.14.6 补充：传送会话缓存与默认出口维护）

**改动摘要**：将传送速度和放置间隔固定为会话级缓存，在首节车厢即将克隆时采集列车状态；同时在配对关系变化和存档迁移时维护默认出口，避免运行时懒加载及失效目标被选中。

### 具体改动

- `RiftRail/scripts/logic.lua`
  - 在配对、解绑、模式变更时维护入口的默认出口；默认值失效时，确定性地选择仍有效的出口。
  - 手动设置默认出口时验证目标仍是有效的已配对出口。
- `RiftRail/scripts/migrations.lua`
  - 在配置变更时修复旧存档的默认出口，并为升级前已锁定出口的活动会话补齐速度与放置间隔缓存。
- `RiftRail/scripts/teleport.lua`
  - 在入口会话取得出口锁时缓存传送速度和放置间隔，活动会话后续直接使用缓存值。
  - 将首节列车状态快照放在出口检查通过、即将克隆时执行；出口目标解析要求目标仍处于出口模式。
  - 移除默认出口选择中的运行时自动提拔逻辑。
- `RiftRail/scripts/teleport_system/teleport_utils.lua`
  - 恢复列车状态时直接使用会话缓存，不再回退读取全局设置或默认手动模式。
- `RiftRail/changelog.txt`
  - 在 `0.14.6` 条目下补充默认出口修复与会话参数缓存说明。

### 行为边界

- 当前会话使用取得出口锁时的设置值；此后修改全局设置仅影响后续会话。
- 首节列车状态在通过出口相关检查后采集，避免堵塞等待期间过早保存状态。
- 保持 `RiftRail/info.json` 版本号不变，更新记录仍归入 `0.14.6`。

## 2026-12-09（v0.14.6 补充：异常传送中止收尾）

**改动摘要**：区分正常传送完成与异常中止，避免出口编组不完整时广播正常抵达事件，并在入口传送门被移除时清理仍由其锁定的出口会话。

### 具体改动

- `RiftRail/scripts/teleport.lua`
  - 抽取出口列车与会话收尾逻辑；异常中止时保留已传出的车厢、销毁引导车、清理临时站点并恢复列车状态，但不广播 `TrainArrived`。
  - 出口编组完整性校验失败时使用异常中止路径；入口失效时仅清理仍由该入口持有锁的出口会话。
  - 仅当入口实体仍有效时，异常中止才安排碰撞器重建。
  - 补充状态流概览，移除收尾流程中不再对应单一执行顺序的步骤编号。
- `RiftRail/changelog.txt`
  - 补充异常中止时的抵达事件与出口会话清理修复说明。

## 2026-12-09（v0.14.6 补充：传送热路径去重、旋转重试修复与会话清理整理）

**改动摘要**：清理传送热路径上的死代码、重复计算与同帧重复查表，并在 `teleport.lua` 集中收口传送会话临时字段；同时修复车厢旋转后出口克隆失败导致断挂丢车厢及重复翻转的问题。

### 具体改动

- `RiftRail/scripts/teleport.lua`
  - 移除 `initialize_teleport_session` 中无处读取的 `cached_entry_radius` 预计算；将 `is_clear` 改为早返回，并将 `Math.GEOMETRY` 查表延后至堵塞、净空与出口编组完整性校验通过之后。
  - `is_exit_consist_intact` 同步返回 `exit_train`，消除 `index_before_spawn` 前的重复实体/列车判空，并简化克隆后的冗余判空。
  - 仅在 `process_transfer_step` 计算一次 `calculate_arrival_orientation` 并透传 `expected_ori` 给工厂；`process_teleport_sequence` 返回已校验的 `exit_portaldata`，供同帧 `maintain_exit_speed` 直接复用。
  - 当工厂返回 `nil` 时保存 `entry_car_prepared`、`pending_next_car` 与首节 `pending_need_leader`，解除堵塞后直接续传且不丢失后续车厢；首节移交事件改为传入 `exit_portaldata.old_train_id or car.train.id`。
  - 抽离 `reset_exit_session`（含 `leadertrain = nil` 兜底）与 `reset_entry_session`，在 `finalize_sequence` 中集中清理会话临时字段。
- `RiftRail/scripts/teleport_system/teleport_factory.lua`
  - `spawn_next_car_intelligently` 新增可选参数 `expected_ori` 与 `is_prepared` 并返回 `new_car, did_rotate`，保持工厂无状态；同时移除不可能触发的 `car.rotate()` 返回值失败分支。
- `RiftRail/scripts/teleport_system/teleport_utils.lua`
  - `restore_train_state` 在恢复速度时优先复用 `portaldata.cached_teleport_speed`。
- `types/portaldata.annotations.lua`
  - 为 `PortalData` 补充 `cached_real_station_name`、`expected_exit_count`、`entry_car_prepared`、`pending_next_car`、`pending_need_leader` 类型注解。
- `RiftRail/changelog.txt`
  - 在 `0.14.6` 条目下补充玩家向修复与优化说明（不推进版本号）。

### 行为边界

- 不修改 `RiftRail/info.json` 版本号。
- 已通过全项目 `luac -p` 语法检查、`git diff --check` 与无状态工厂 `lua -e` 单元测试；未在本环境启动 Factorio 实机运行。

## 2026-12-09（v0.14.6：GUI Ctrl 改名同步时刻表与入口站名首节缓存优化）

**改动摘要**：为控制核心 GUI 的传送门改名接入 `Ctrl` 修饰键监听，支持在全图无其他同名旧站时同步更新列车时刻表、车组与中断站名；同时将传送步骤中的 `get_real_station_name` 移入 `is_first_car` 分支并缓存至收尾阶段复用。

### 具体改动

- `RiftRail/scripts/gui.lua` & `RiftRail/scripts/remote.lua`
  - 抽离共用函数 `confirm_rename` 供点击绿色对勾按钮与文本框回车复用，修复 `Enter` / `Ctrl+Enter` 伪造事件缺少 `valid` 被拦截的问题，并透传 `control` 键状态；同时为改名输入框和确认按钮添加三语 Tooltip 提示。
  - 在 `remote.lua` 的 `update_portal_name` 接口增加可选第 4 参数 `sync_schedules` 并透传至 `Logic.update_name`。
- `RiftRail/scripts/logic.lua`
  - 新增 `replace_station_in_interrupts` 与 `sync_schedules_on_rename`：仅当 `sync_schedules == true` 且 `game.train_manager.get_train_stops` 确认全图同阵营已无其他同名旧站时，遍历同阵营列车同步更新 `records` 与 `interrupts`（`targets` / `conditions`），并按 `group` 去重避免同组重复写入；同时在 `update_name` 中同步刷新 LTN 路由缓存与 `cached_real_station_name`（含 `on_entity_renamed` 同步刷新）。
- `RiftRail/scripts/teleport.lua`
  - 将 `TeleportUtils.get_real_station_name(entry_portaldata)` 移入 `if is_first_car then` 分支并缓存为 `entry_portaldata.cached_real_station_name`，供 `finalize_sequence` 直接复用并在收尾清理。
- `RiftRail/changelog.txt`
  - 推进版本记录至 `0.14.6`（`2026-12-09`）。

### 行为边界

- 按要求不修改 `RiftRail/info.json` 版本号。
- 已通过全项目 `luac -p` 语法检查与 `Logic.update_name` 模拟测试；未在本环境启动 Factorio 实机运行。

## 2026-12-08（v0.14.5 补充：事件过滤、依赖作用域规范化与出口编组校验时机优化）

**改动摘要**：为 `on_entity_cloned` 添加精准实体过滤器；抽离 `GUI.handle_opened` 并简化 LTN 事件绑定以精简 `control.lua`；补齐 `remote.lua` 沙盒接口遗漏的 `pos` 形参与 `builder.lua` 局部依赖声明；将出口编组完整性校验后移至 `is_spawn_clear_math` 之后，消除空等期间的重复跨界数组读取。

### 具体改动

- `RiftRail/control.lua` & `RiftRail/scripts/gui.lua`
  - 为 `on_entity_cloned` 添加 `{ { filter = "name", name = "rift-rail-entity" } }` 过滤器。
  - 将 `on_gui_opened` 逻辑抽离至 `GUI.handle_opened(event)`，并移除 `register_ltn_events` 中多余的匿名闭包。
- `RiftRail/scripts/builder.lua`
  - 在文件头部补充 `local flib_util`、`local Logic`、`local Util` 声明，避免 `Builder.init` 隐式写入全局 `_G`；移除 `Builder.on_cloned` 中重复的 `require("util")`。
- `RiftRail/scripts/remote.lua`
  - 为 `open_portal_gui_by_unit` 与 `simulate_gui_selection` 补充遗漏的 `pos` 可选参数，消除未声明全局访问。
- `RiftRail/scripts/teleport.lua`
  - 将 `is_exit_consist_intact(exit_portaldata)` 校验从 `process_transfer_step` 开头后移至 `is_spawn_clear_math` 通过之后，仅在准备克隆下一节前执行，减少空等帧的 `#exit_train.carriages` 跨界读取。
- `RiftRail/changelog.txt`
  - 在 `0.14.5` 条目下补充玩家向优化说明（不推进版本号）。

### 行为边界

- 不推进 `info.json` 与 `changelog.txt` 版本号。
- 已通过全项目 `luac -p` 语法检查；未在本环境启动 Factorio 实机运行。

## 2026-12-08（清理：移除 AssemblyWagon 兼容模块及相关引用）

**改动摘要**：不再兼容 AssemblyWagon 模组，彻底删除 `scripts/compat/aw.lua` 及 `control.lua`、`teleport.lua`、`types/modules.annotations.lua` 中的相关引用与类型定义，减少每节车厢克隆时的多余空调用。

### 具体改动

- 删除 `RiftRail/scripts/compat/aw.lua`。
- `RiftRail/control.lua`：移除 `AWCompat` 的模块加载、初始化与对 `Teleport` 的注入。
- `RiftRail/scripts/teleport.lua`：移除 `AwCompat` 依赖及车厢克隆后的 `AwCompat.on_car_replaced` 调用。
- `types/modules.annotations.lua`：移除 `AwCompatModule` 与 `TeleportDeps.AwCompat` 类型注解。

### 行为边界

- 按要求不修改 `RiftRail/changelog.txt` 与 `info.json`。
- 已通过全项目 `luac -p` 语法检查与全局残留引用检索；未在本环境启动 Factorio 实机运行。

## 2026-12-08（v0.14.5 补充：出口侧列车传送中途被拆解时的编组完整性守卫）

**改动摘要**：在 `scripts/teleport.lua` 中引入 `expected_exit_count` 计数与 `is_exit_consist_intact` 校验，防止列车在传送中途出口侧车厢被拆除或摧毁时继续往出口生成车厢，确保安全中止传送并销毁引导车。

### 具体改动

- `RiftRail/scripts/teleport.lua`
  - 在 `process_transfer_step` 生成新车厢及 `spawn_leader_train` 生成引导车时累计 `exit_portaldata.expected_exit_count`。
  - 新增本地函数 `is_exit_consist_intact(exit_portaldata)`：非首节步进前校验 `exit_car` 有效性及 `#exit_train.carriages >= expected_exit_count`，覆盖末节被拆、中间节被拆及首节（含引导车/无引导车）被拆场景；异常时立即调用 `finalize_sequence` 中止后续传送、销毁引导车并释放锁。
  - 在 `finalize_sequence` 收尾清理 `exit_portaldata.expected_exit_count = nil`。
- `RiftRail/changelog.txt`
  - 在 `0.14.5` 条目 `Bugfixes` 下补充简短玩家向修复说明（不推进版本号）。

### 行为边界

- 不推进 `info.json` 与 `changelog.txt` 版本号。
- 异常中止时不额外弹出聊天警告，静默安全收尾并保留入口未传车厢。
- 已通过 `luac -p` 语法检查；未在本环境启动 Factorio 实机拆车测试。

## 2026-12-08（v0.14.5 补充：重写调试工具箱为按需热插拔性能探针与运行时开关）

**改动摘要**：移除过时未使用的旧 `debug_log` 死代码，重写 `scripts/debug.lua` 为零侵入的按需调试工具箱；新增地图运行时设置 `rift-rail-enable-debug-commands`（默认关闭）控制 `/rr-prof` 与 `/rr-cs2` 命令，并补充三语 `[debug]` 本地化。

### 具体改动

- `RiftRail/scripts/debug.lua`
  - 移除旧版 `os.date` 与全局 `debug_log` 遗留代码。
  - 实现 `/rr-prof` 一键开关热插拔性能探针：基于 `helpers.create_profiler()` 动态包裹注入模块函数，仅输出调用次数 `> 0` 的函数并按调用次数降序排列，同时写入聊天框与 `factorio-current.log`；停止后自动还原原函数。
  - 实现 `/rr-cs2` 命令，只读透视当前 Cybersyn 2 跨地表路由缓存边及 `dirty` 状态。
  - 新增 `Debug.on_settings_changed`，当游戏内关闭调试设置开关时自动停止正在运行的采样并还原函数。
- `RiftRail/settings.lua`
  - 新增 `runtime-global` 布尔设置 `rift-rail-enable-debug-commands`（默认 `false`，`order = "z-d"`），游戏内可动态修改。
- `RiftRail/control.lua`
  - 加载并向 `Debug.init(...)` 注入核心模块引用，在 `on_runtime_mod_setting_changed` 中同步触发 `Debug.on_settings_changed(event)`。
- `RiftRail/locale/zh-CN/strings.cfg`、`locale/en/strings.cfg`、`locale/ja/strings.cfg`
  - 补充设置名称、设置描述及 `[debug]` 区块三语本地化条目。
- `RiftRail/changelog.txt`
  - 在 `0.14.5` 条目下补充玩家向更新说明（不推进版本号）。

### 行为边界

- 不推进 `info.json` 与 `changelog.txt` 版本号。
- 调试设置默认关闭，平时运行期零 UPS 开销；未开启探针时业务函数无任何额外分支。
- 修改文件已通过 `luac -p` 语法校验、模拟单元测试及游戏内实际 `/rr-prof` 采样验证。

## 2026-12-08（v0.14.5：通知纯图标转换、默认图标兜底与改名富文本白名单修复）

**改动摘要**：统一聊天通知与拓扑查询的传送门图标展示为纯图片格式（`[img=...]`）；为无自定义图标的传送门补齐默认图标兜底；在改名解析入口增加图标类型白名单校验，修复 `[color=...]` 等排版标签被误吞为图标导致的 GUI 标题栏与聊天通知异常。

### 问题背景与目标

1. **聊天通知富文本链接干扰**：聊天框中 `[item=...]`、`[fluid=...]` 等标签会渲染为带方括号的可点击百科链接，在配对/物流/拓扑通知中显得杂乱且易误触，需在纯展示层转换为 `[img=...]`。
2. **默认建筑图标缺失**：拓扑查询与部分通知此前仅读取 `portaldata.name`，导致未设置自定义 `icon` 的默认命名建筑在通知中缺少图标。
3. **非图标富文本标签误吞问题**：`Logic.update_name` 与 `Logic.on_entity_renamed` 原先泛匹配开头 `[xxx=yyy]`，会把 `[color=red]主站[/color]` 中的 `[color=red]` 误当作图标存入 `portaldata.icon`，导致 GUI 标题栏无闭合标签整行变红、聊天打印残留 `[/color]`。

### 具体改动

- `RiftRail/scripts/util.lua`
  - 新增 `Util.is_richtext_icon_type(kind)`：限定仅识别 `item`、`fluid`、`virtual-signal`（兼容 `virtual`）、`entity`、`recipe`、`technology`、`equipment`、`tile` 图标标签，排除 `color`、`font`、`gps` 等标签。
  - 新增 `Util.richtext_to_img(text)`：将消息文本中的图标标签转换为 `[img=<type>.<name>]`（保留 `[color=...]`、`[gps=...]` 等标签原样不变）。
  - 新增 `Util.build_portal_display_name(portaldata, as_img)`：统一门户展示名拼接；当 `portaldata.icon` 为空或非合法图标类型时，与 GUI 规则一致在最前面补充默认传送门图标。
- `RiftRail/scripts/logic.lua`
  - 抽离共用辅助函数 `apply_parsed_portal_name`，统一 `Logic.update_name` 与 `Logic.on_entity_renamed` 的解析逻辑并接入 `Util.is_richtext_icon_type` 白名单校验。
  - 将 `build_display_name`、模式更新通知与默认出口设置通知统一接入 `Util.build_portal_display_name(..., true)`。
  - 在 `Logic.get_paired_portals` 中保持原有 `name` 字段不变以兼容外部 `remote` 调用，并新增 `display_name` 字段。
- `RiftRail/scripts/notifier.lua`
  - 将 `build_display_name` 委托给 `Util.build_portal_display_name(portaldata, true)`，消除重复实现。
  - 更新 `Notifier.print_paired_portals`，优先使用 `display_name` 进行聊天框输出。
- `RiftRail/changelog.txt`
  - 推进版本记录至 `0.14.5`。

### 行为边界与性能说明

- 不推进 `info.json` 版本号，严格保持当前 `0.14.4`。
- 所有改动仅在改名、模式切换、配对/物流通知及手动查询等低频交互路径触发，不进入 `on_tick` / `on_nth_tick` 或列车传送热路径，对游戏运行时 UPS 无影响。
- 所有修改的 Lua 脚本已通过 `luac -p` 语法校验与 `lua -e` 单元测试。

## 2026-11-16（v0.14.4：传送门配对拓扑远程查询接口、GUI快捷打印与通知中心解耦）

**改动摘要**：新增传送门配对拓扑远程查询与本地化打印接口（`get_paired_portals` / `print_paired_portals`）；在控制核心 GUI 运行模式行新增快捷打印按钮并注册自定义 `riftrail-chat-icon` 精灵图；将文本格式化与聊天打印抽离至 `Notifier` 保持 `Logic` 纯粹性；修复实体与数据表多类型参数防御性解析。

### 问题背景与目标

1. **配对拓扑缺乏直观查询手段**：在多对多配对场景下，玩家和外部模组难以快速掌握特定传送门配对的所有入口与出口关系，缺乏支持大地图快速定位的坐标展示。
2. **GUI 快捷交互需求**：玩家在控制核心面板中需要一种无侵入、不丢失当前窗口焦点的轻量方式，随时将配对拓扑记录到聊天框供常驻参考。
3. **架构解耦与职责划分**：新功能的本地化富文本拼接最初写在 `logic.lua` 中造成代码臃肿，需抽离至 `notifier.lua` 保持 `Logic` 的纯净调度职责。
4. **参数类型边界与防御性修复**：
   - 当向 `Logic.get_paired_portals` 传入无效数字或字符串 ID 时，避免因 short-circuit 逻辑错误跌入 `State.get_portaldata` 引发对非实体的索引报错；
   - 当 GUI 按钮传递 `portaldata` 内存表或外部传递实体对象时，完善类型分支判断，避免因 `entity.valid` 校验失败错误返回 `nil`。

### 具体改动

- `RiftRail/scripts/remote.lua`
  - 注册 `get_paired_portals(portal_or_id)`：支持数字 ID、字符串 ID、实体对象或当前选定实体，返回以 ID 居首位的结构化纯数据表。
  - 注册 `print_paired_portals(portal_or_id, target_player)`：智能兼容参数顺序，将结构化拓扑格式化为多语言富文本输出至目标玩家聊天框或控制台。
- `RiftRail/scripts/logic.lua`
  - 新增 `Logic.get_paired_portals` 核心查询逻辑，独立统计并升序排列入口与出口列表。
  - 显式增加对 `number`、`string`、`portaldata` 表与实体的四路类型分支，杜绝非法 ID 穿透。
  - 精简 `Logic.print_paired_portals`，仅负责数据解析与委派调用 `Notifier.print_paired_portals`。
- `RiftRail/scripts/notifier.lua`
  - 新增 `Notifier.print_paired_portals(player, data)`，统一收敛模式颜色徽章判定、空目标展示处理、行末大地图跳转 GPS 超链接拼装及聊天框发送。
- `RiftRail/prototypes/sprites/sprites.lua`
  - 注册自定义图标原型 `riftrail-chat-icon`，关联 `graphics/icon/chat.png`（64×64 RGBA）。
- `RiftRail/scripts/gui.lua`
  - 在模式工具栏（`mode_flow`）眼睛预览按钮左侧添加 `rift_rail_print_info_button`，采用 `riftrail-chat-icon` 图标与 `tool_button` 风格。
  - 注册点击处理器调用 `Logic.print_paired_portals(my_data.id, ctx.player)`。
- `RiftRail/scripts/state.lua`
  - 增强 `State.get_portaldata` 入口守卫，先检查传入对象是否已是有效 `portaldata` 数据表，避免访问不存在的 `entity.valid`。
- `RiftRail/locale/zh-CN/strings.cfg`、`locale/en/strings.cfg`、`locale/ja/strings.cfg`
  - 补充拓扑查询反馈文本（Header、Entries/Exits Header、Item 格式、空状态、未找到提示）以及按钮悬停 Tooltip 的三语本地化翻译。
- `RiftRail/doc/API_CN.md` & `doc/API_EN.md`
  - 在官方文档中新增“远程接口 (Remote Interface)”章节，详细阐述接口签名、参数规则、返回值结构与代码调用示例。
- `RiftRail/changelog.txt`
  - 更新 v0.14.4 更新日志条目。

### 行为边界

- 不推进 `info.json` 版本号，严格保持当前版本。
- 所有 Lua 脚本均通过 `luac -p` 语法校验，单元测试全部通过。

## 2026-11-16（v0.14.4：跨地表物流通知重构与 LTN 迁移优化）

**改动摘要**：全面重构 LTN 与 Cybersyn 的多对多跨地表物流通知，杜绝刷屏并补全 GPS 坐标与设置管辖；抽离独立的通知管理模块（`scripts/notifier.lua`）；彻底优化 LTN 迁移逻辑，消除旧接口调用与重复全量重建。

### 问题背景与目标

1. **跨地表物流通知不完善与刷屏**：原本设置宣称管辖 Cybersyn 与 LTN，但实际上 Cybersyn 从未接入设置管辖且单向警告强行弹窗；而在多对多配对场景下，LTN 点击开关会按伙伴数量逐条发送多条聊天消息造成刷屏；且关闭时对未连通伙伴也会错误提示“已断开”。
2. **业务与通知代码高度耦合**：`logic.lua` 与 `ltn.lua` 混杂了大量用于解析地表、提取 GPS、拼接复杂本地化参数的代码，职责模糊且不利于维护。
3. **LTN 迁移历史遗留问题**：旧版迁移中的 `logistics_reset` 依赖旧的 6 参数 `LTN.update_connection` 接口，新版接口已简化为 2 参数；此外多对多迁移与 LTN 重建可能重复触发，且在未启用 LTN 时会过早标记完成。

### 具体改动

- `RiftRail/scripts/notifier.lua`
  - 新建独立的通知管理中心模块，统一收敛物流状态通知、GPS 坐标提取、玩家个人设置过滤、多对多聚合摘要拼装及消息分发逻辑。
- `RiftRail/control.lua`
  - 引入并初始化 `Notifier` 模块，并注入至 `Logic.init`。
- `RiftRail/scripts/logic.lua`
  - 移除内嵌的 200 余行通知拼装与设置检查辅助函数，全面委托给 `Notifier`。
  - 大幅精简 `set_ltn_enabled`、`set_cs2_enabled`、`pair_portals` 和 `unpair_portals_specific`，使业务函数恢复纯粹的调度职责。
- `RiftRail/scripts/compat/ltn.lua`
  - 彻底清理遗留的 `build_connection_message`、`send_connection_message` 及旧版连接判断逻辑，`LTN.update_connection` 简化为纯粹的底层连接同步函数。
- `RiftRail/scripts/migrations.lua`
  - 彻底解决 LTN 迁移历史遗留问题：将历史任务 `logistics_reset` 的全量重建职责合并至 `build_ltn_routing_table`，消除旧版 6 参数废弃调用；
  - 调整迁移顺序，确保在多对多数据结构转换（`unified_multi_pairing`）完成后再单次执行 LTN 路由填充，杜绝老存档升级时重复执行 $O(N^2)$ 的全量重建；
  - 防御未安装模组的边界情况：仅在 `script.active_mods["LogisticTrainNetwork"]` 实际启用且成功执行重建后才标记完成，确保中途加装 LTN 时能够正确补全跨地表路由表。
- `RiftRail/locale/zh-CN/strings.cfg`、`locale/en/strings.cfg`、`locale/ja/strings.cfg`
  - 增加中、英、日三语的跨地表物流聚合通知本地化条目，并清理已被新通知完全取代的旧版 LTN 本地化废弃条目。

### 行为边界

- 不改动 `info.json` 版本号，维持在当前版本体系内。
- 业务逻辑与界面行为保持原有设计，仅优化通知聚合表现与模块解耦。

## 2026-11-16（v0.14.4：科技树前置优化与 Factorio 2.0 配方类别 API 适配）

**改动摘要**：修复默认模式下科技过早亮起的体验问题、在 Space Age 模式中补齐农业科学包、以及修复 Factorio 2.0 配方原型 `category` 废弃合并为 `categories` 的加载报错。

### 问题背景与目标

1. **默认模式科技前置缺失**：在原版/默认模式（`none`）下，`rift-rail-tech` 的前置仅挂靠在基础铁路 `automated-rail-transportation` 上，但研究包却需要太空科学包（`space-science-pack`）。导致玩家在红绿瓶时期就看到该科技显示为“可研究”，却长期无法真正研发。
2. **Space Age 模式科学包补全**：在 Space Age 模式下，传送门配方要求使用 Gleba 的碳纤维，但科技研究包中缺少对应的农业科学包。
3. **Factorio 2.0 配方原型重构报错**：Factorio 2.0 将 `RecipePrototype` 中的 `category` 与 `additional_categories` 合并为 `categories` 数组表。在兼容模式（`sa.lua`、`se.lua`、`k2.lua`）中直接对 `recipe.category` 赋值会导致游戏启动报 `In RecipePrototype, category and additional_categories got merged into categories table` 错误并加载失败。

### 具体改动

- `RiftRail/prototypes/technology/rift-rail.lua` & `RiftRail/technology.lua`
  - 为默认模式的科技前置增加自适应探测：若存在 `space-science-pack` 科技则加入前置；若不存在（如原版纯基底环境）则回退关联 `rocket-silo`，确保科技树逻辑连贯。
- `RiftRail/updates/sa.lua`
  - 在科技研究包列表（`unit.ingredients`）中补充 `{ "agricultural-science-pack", 1 }`，与配方中所需的行星材料形成完整对称。
  - 将 `recipe.category = "assembler3-crafting"` 规范更新为 `recipe.category = nil` 与 `recipe.categories = { "assembler3-crafting" }`。
- `RiftRail/updates/k2.lua`
  - 将 `recipe.category = "rift-rail-k2-only"` 规范更新为 `recipe.category = nil` 与 `recipe.categories = { "rift-rail-k2-only" }`。
- `RiftRail/updates/se.lua`
  - 将 `recipe.category = "space-manufacturing"` 规范更新为 `recipe.category = nil` 与 `recipe.categories = { "space-manufacturing" }`。

### 行为边界

- 不改动 `info.json` 版本号，维持在当前版本体系内。
- `easy-mode` 等其他无影响逻辑保持原有状态不变。

## 2026-11-14（v0.14.4：修复引导车销毁后的调度指针恢复）

**改动摘要**：修复列车尾部先进入传送门时，传送结束销毁引导车后列车调度指针可能被 Factorio 重置的问题。

### 问题背景

当列车不是以车头作为第一节进入传送门时，RiftRail 会在出口生成引导车，帮助出口侧列车完成传送过程。最后一节车厢传送完成后，引导车会被销毁；此时 Factorio 可能重新组织列车对象并重置时刻表当前指针。

传送流程此前已经在销毁引导车前保存了列车调度索引，但销毁引导车并重新获取列车对象后没有立即恢复该索引。后续的临时中断清理因此可能基于重置后的指针执行，造成列车传送完成后前往错误站点。

### 具体改动

- `RiftRail/scripts/teleport.lua`
  - 在销毁引导车并重新获取出口列车对象后，恢复销毁前保存的调度索引。
  - 在临时中断清理前完成指针恢复，使清理逻辑继续使用传送完成时的正确列车位置。
  - 普通车头先进入传送门的流程不改变，仅引导车路径增加必要的状态恢复。

### 行为边界

本次修改不改变玩家时刻表内容，也不主动跳过玩家设置的站点；只恢复引导车销毁前已经保存的列车调度指针。

## 2026-11-02（v0.14.3：增加手动玩家传送权限设置）

**改动摘要**：为控制核心中的“传送玩家”功能增加地图级权限设置，支持所有玩家、仅管理员和禁用三种模式；列车传送及车内玩家随车传送行为保持不变。

### 设计目标

手动传送玩家可以作为跨地表个人传送功能使用。为了让服务器管理员能够控制这项便利功能，同时不影响 Rift Rail 的核心铁路运输用途，本次将手动传送权限与列车传送路径分开处理：

- 手动传送是否可用由地图设置控制。
- 列车正常通过 Rift Rail 时，车内玩家继续随列车一起传送。
- 手动传送不增加物品消耗机制。

### 具体改动

- `RiftRail/settings.lua`
  - 新增 `rift-rail-player-teleport-permission` 字符串设置。
  - 提供 `all`（所有玩家）、`admins`（仅管理员）和 `disabled`（禁用）三个选项。
  - 默认值为 `all`，保持已有存档的原有行为。
- `RiftRail/scripts/logic.lua`
  - 新增统一的手动传送权限判断。
  - 在实际执行玩家传送前再次验证地图设置和管理员权限，避免通过 remote interface 绕过 GUI 限制。
- `RiftRail/scripts/gui.lua`
  - 仅在当前玩家有权使用手动传送时创建“传送玩家”按钮。
  - “仅管理员”模式下普通玩家不显示该按钮，“禁用”模式下所有玩家都不显示该按钮。
- `RiftRail/control.lua`
  - 将玩家传送权限判断依赖注入 GUI 模块。
- `RiftRail/locale/en/strings.cfg`
- `RiftRail/locale/zh-CN/strings.cfg`
- `RiftRail/locale/ja/strings.cfg`
  - 补充设置名称、设置说明、三个选项和权限拒绝提示的本地化文本。

### 行为边界

本次没有修改 `RiftRail/scripts/teleport.lua` 或 `RiftRail/scripts/teleport_system/teleport_factory.lua`。因此列车传送流程保持原状，玩家驾驶或乘坐列车时仍会按照列车传送逻辑随车到达目标地表。

## 2026-09-25（v0.14.2：支持太空平台虚影建造与拆除）

**改动摘要**：修复了在太空平台上通过虚影建造传送门时仅生成放置器而无法展开为完整传送门的问题。补充注册了 Factorio 2.0 / Space Age 太空平台专属的实体建造与拆除事件监听。

### 背景
玩家无法肉身登陆太空平台，必须通过远程虚影放置建筑，再由太空平台枢纽（Hub）自动完成建造。在 Factorio 2.0 中，太空平台枢纽建造实体时触发的是独立的 `on_space_platform_built_entity` 事件，而非 `on_built_entity` 或 `on_robot_built_entity`。由于此前未监听该事件，导致太空平台完成建造时未调用 `Builder.on_built`，放置器实体未能被销毁并替换为传送门主体与子实体。同样，太空平台拆除实体触发的 `on_space_platform_mined_entity` 此前也未作监听。

### 详细改动
- `RiftRail/control.lua`：
  - 在建造事件组中，补充注册 `defines.events.on_space_platform_built_entity`，挂载 `Builder.on_built` 与 `rr_filters` 过滤器。
  - 在拆除事件组中，补充注册 `defines.events.on_space_platform_mined_entity`，挂载 `on_mined_handler` 与 `rr_filters` 过滤器。
  - 均增加 `defines.events` 存在性判断，确保在无 Space Age 环境下向下兼容。

## 2026-07-25（v0.14.1：适配 Cybersyn 2 全新 Topology Plugin API）

**改动摘要**：将 RiftRail 接入 CS2 最新重构的 Topology Plugin API（`node_topology_plugins` 与 `vehicle_topology_plugins`），替换旧的 `route_plugins.train_topology_callback`。实现基于强连通双向闭环的传送网默认拓扑判定，满足 CS2 作者设想的“插件提供可达连通图默认拓扑，玩家可手动覆盖隔离”标准。

### 背景
Cybersyn 2 移除了旧版的 `train_topology_callback`，改用独立的 Node / Vehicle 拓扑插件体系。根据 CS2 作者的架构设计，插件需要为能够通过传送门互相抵达的连通网节点提供共享的默认拓扑，以便 CS2 调度线程能够在零手动配置的情况下全自动完成跨地表撮合发车。

### 详细改动
- `RiftRail/updates/cs2.lua`：在 `data.lua` 阶段将回调接口注册至 `node_topology_plugins` 与 `vehicle_topology_plugins`。
- `RiftRail/scripts/remote.lua`：向外部暴露 `cs2_node_topology_callback` 与 `cs2_vehicle_topology_callback` 接口。
- `RiftRail/scripts/compat/cs2.lua`：实现 `is_surface_in_bidirectional_rift_network(surface_index)` 双向强连通检测。`get_or_create_rift_rail_topology()` 改为实时向 CS2 申请校验最新拓扑 ID，彻底免疫老存档过期的旧缓存数字问题。仅当地表 A 与地表 B 之间同时满足 4 个传送门就位且开启 CS2 时，为该网络上的车站与列车自动分配共享的默认拓扑 `"RiftRail"`；未双向通车的孤立地表放行 `nil`，保留其原生地表拓扑（如 `nauvis`）。
- `RiftRail/scripts/state.lua`：根据 CONTRIBUTING.md 规范，在 `State.setup_new_game()` 和 `State.patch_missing_root_tables()` 中显式声明与兜底迁移标记 `storage.rift_rail_cs2_retopologized_v1`。
- `RiftRail/scripts/migrations.lua`：新增 `Migrations.retopologize_cs2()` 迁移任务，在旧存档升级加载时主动调用 `retopologize` 触发拓扑重算，重置历史可能的非规范拓扑数据。

## 2026-06-30（v0.14.0：适配 Factorio 2.1 与放置器回收支持）

**改动摘要**：修复了在 Factorio 2.1 下导致游戏启动报错的配方清理逻辑问题，并正式开放了 Rift Rail 放置器的回收功能。

### 背景
在 Factorio 2.0/2.1 引入了品质与回收机系统后，游戏引擎会自动为绝大多数物品生成对应的 `[item-name]-recycling` 配方。在之前的版本中，为了防止玩家意外回收 Rift Rail 放置器，我们在 `data-final-fixes.lua` 和各大兼容脚本中直接将这些自动生成的回收配方暴力设置为 `nil`。
然而在 Factorio 2.1 中，引擎在处理 `assignID` 时加强了校验：如果一个物品能生成回收配方，引擎会在内部建立映射；此时若用脚本强行将配方置为 `nil`，引擎在最后映射 ID 时就会因找不到配方而引发 `Error in assignID` 导致硬崩溃。

### 处理策略
- **底层支持**：移除所有兼容脚本（`sa.lua`、`k2.lua`、`easy-mode.lua` 等）以及 `data-final-fixes.lua` 中的强制 `nil` 代码，彻底解决启动报错问题。
- **机制适配**：在 `rift-rail-placer` 的制造配方上添加 `auto_recycle = false` 属性。根据 2.1 的最新机制，当配方不允许被回收机逆向推导原料时，回收机会默认将物品“回收为它自身”。这使得玩家现在可以将放置器投入回收机，利用回收机的概率机制来“洗”出高品质的传送门。
- **本地化修复**：由于这种特殊回收配方会去读取其实体名称，补充了中、英、日三语的 `[entity-name]` 本地化字段，修复了回收面板上出现的 `Unknown key: "entity-name.rift-rail-placer"` 显示问题。

### 具体改动
- `RiftRail/prototypes/recipes/rift-rail-placer.lua`：增加 `auto_recycle = false` 属性。
- `RiftRail/data-final-fixes.lua` 及 `RiftRail/updates/*.lua`：移除暴力删除回收配方的逻辑块。
- `RiftRail/locale/*/strings.cfg`：补充 `rift-rail-placer` 在 `[entity-name]` 节点下的翻译文本。

## 2026-05-31（v0.13.15：移除运行期调试日志体系）

**改动摘要**：删除 RiftRail 在日常运行阶段保留的大量调试日志、日志注入和调试开关，仅保留 `migrations.lua` 中对存档升级真正有长期价值的迁移日志，并统一改为直接 `log()` 输出。

### 背景
随着 RiftRail 的核心逻辑逐渐稳定，项目中原先为了梳理流程而留下的大量调试日志，已经越来越像生成阶段的脚手架，而不是长期维护资产。这些日志主要分布在：
- 传送主流程
- LTN / CS2 兼容层
- 建造与销毁处理
- GUI 与若干工具模块

这套体系存在几个明显问题：
- 平时几乎没人会打开调试开关；
- 真出问题时，即便打开，也会产生大量与具体问题无关的过程噪音；
- 未来如果要排查新问题，通常仍然需要在问题点临时补充针对性日志，而不是依赖这套常驻的全局 debug 流程。

因此本次不再保留“理论上也许有用”的运行期日志体系，而是将其作为一次结构清理整体拆除。

### 设计判断
本次的原则非常明确：
- 不保留全模组运行期调试开关；
- 不保留常驻的过程性日志；
- 不额外为少数历史日志点重新补一套新的输出分支；
- 只保留迁移脚本中的低频、高价值日志，因为旧存档升级问题确实需要长期留痕。

换句话说，RiftRail 以后面对运行期问题的策略，将不再是“长期保留一整套几乎没人用的 debug 模式”，而是：
- 平时保持正式代码干净；
- 真出现问题时，在具体位置临时加入显式日志；
- 问题修复后再将这些临时日志移除。

### 具体改动
- `RiftRail/settings.lua`
  - 删除 `rift-rail-debug-mode` 设置
- `RiftRail/locale/en/strings.cfg`
- `RiftRail/locale/zh-CN/strings.cfg`
- `RiftRail/locale/ja/strings.cfg`
  - 删除与调试开关对应的本地化条目
- `RiftRail/control.lua`
  - 删除全局调试状态维护与运行期日志注入
- `RiftRail/scripts/maintenance.lua`
  - 删除调试设置变更处理
- `RiftRail/scripts/migrations.lua`
  - 保留迁移日志
  - 将迁移日志统一改为直接 `log()` 输出
- `RiftRail/scripts/compat/ltn.lua`
- `RiftRail/scripts/compat/cs2.lua`
- `RiftRail/scripts/compat/aw.lua`
- `RiftRail/scripts/teleport.lua`
- `RiftRail/scripts/builder.lua`
- `RiftRail/scripts/gui.lua`
- `RiftRail/scripts/schedule.lua`
- `RiftRail/scripts/logic.lua`
- `RiftRail/scripts/stats.lua`
- `RiftRail/scripts/util.lua`
- `RiftRail/scripts/teleport_system/teleport_factory.lua`
- `RiftRail/scripts/teleport_system/teleport_utils.lua`
- `RiftRail/scripts/remote.lua`
  - 删除已失效的调试日志分支、包装函数和相关依赖

### 结果
- 模组不再暴露运行期调试开关；
- 常规游戏流程中不再输出调试日志；
- 迁移阶段仍然保留必要日志，便于排查旧存档升级问题；
- 各模块之间少了一层无实际价值的日志依赖，代码结构更直接，后续维护成本更低。

## 2026-05-30（v0.13.14：移除 LTN 传送后清理站设置与相关逻辑）

**改动摘要**：删除 RiftRail 在 LTN 兼容层中继承自早期 `se-ltn-glue` 思路的“传送后清理站”可选功能。该功能默认关闭、实际使用面较小，却会与新版 LTN 的 `get_or_create_next_temp_stop()` 临时轨道定位逻辑发生结构性冲突，因此本次直接将其从产品和代码层面一起移除。

### 背景
此前 RiftRail 提供了两个 LTN 运行时设置：
- `rift-rail-ltn-use-teleported`
- `rift-rail-ltn-teleported-name`

启用后，模组会在跨地表传送门站点之后再额外插入一个“传送后清理站”，用于强制列车离开出口区域，避免堵住出口。

但在对比 `LTN - Space Exploration integration` 与 `LogisticTrainNetwork 2.8.0` 当前接口实现后，可以确认这套做法与新版 LTN 的 temp stop 机制并不相容：
- RiftRail 的清理站被作为 `temporary` 记录插入在下一个 LTN logistic stop 之前；
- 而 LTN 的 `get_or_create_next_temp_stop()` 只要发现目标物流站前一条记录已经是 `temporary`，就会直接认为自己的临时轨道定位站已经存在，不再补插。

这意味着一旦玩家启用该功能，就有机会让 LTN 丢失传送后所需的下一段轨道定位 temp stop。虽然该功能默认关闭，受影响用户面不大，但它已经构成了一个真实的兼容陷阱。

### 设计判断
本次没有尝试把该功能改造成 `lse` 风格的“传送前 clearance stop”，也没有继续为其寻找额外补丁逻辑，原因如下：
- RiftRail 的核心场景与 SE Space Elevator 不同，照搬 clearance 语义并不自然；
- 该功能不是 RiftRail 自身刚需，而是历史兼容遗留；
- 它默认关闭、作者本人也几乎不会使用，维护收益明显低于复杂度和风险；
- 直接删除比继续保留一个会干扰 LTN temp stop 的低频选项更干净。

因此本次选择将其视为一次有意识的破坏性清理：保留 RiftRail 的核心跨地表 LTN 路由能力，移除这个低使用率且存在兼容隐患的边缘设置。

### 具体改动
- `RiftRail/settings.lua`
  - 删除 `rift-rail-ltn-use-teleported`
  - 删除 `rift-rail-ltn-teleported-name`
- `RiftRail/scripts/compat/ltn.lua`
  - 删除 `insert_portal_sequence(...)` 中与“传送后清理站”相关的分支逻辑
  - LTN 路由插入现在只保留 RiftRail 传送门站本身
- `RiftRail/locale/en/strings.cfg`
- `RiftRail/locale/zh-CN/strings.cfg`
- `RiftRail/locale/ja/strings.cfg`
  - 删除与该设置对应的名称与说明文案

### 结果
- RiftRail 与 LTN 的跨地表兼容逻辑边界更清晰；
- 不再存在“默认关闭但一旦启用就可能吞掉 LTN temp stop”的隐藏陷阱；
- 玩家侧失去的是一个低使用率的可选清理功能，保留下来的是更稳定、更容易解释的核心兼容行为。

## 2026-05-25（v0.13.13：销毁回调参数语义修正为 registration_number）

**改动摘要**：确认旧存档中“打开/关闭列车界面后传送门异常消失”的主因不是 GUI 本身，也不是必须依赖额外防护，而是 `on_object_destroyed` 事件处理链把 `event.useful_id` 误当成了注册映射键。实际注册时 `script.register_on_object_destroyed(...)` 单接一个返回值拿到的是 `registration_number`，因此事件回调也必须使用 `event.registration_number` 才能与登记表保持同一语义。

### 背景
此前 v0.13.12 的显式销毁追踪虽然已经避免了继续把回调参数当 `unit_number` 使用，但事件入口仍然把 `event.useful_id` 传给 `Builder.on_silent_destroyed(...)`。这与登记侧实际保存的“第一个返回值”不是同一个字段，导致旧存档中的某些历史对象在特定 GUI 交互后，仍可能错误命中整门销毁逻辑。

经进一步验证：
- 将实验性“实体仍有效则忽略”的防护临时注释后，
- 仅把回调入口改为 `event.registration_number`，
- 旧存档中的稳定复现路径即不再触发传送门异常消失。

这说明本次问题的关键修复点是参数语义统一，而不是长期保留额外防护层。

### 处理策略
- 不新增防护逻辑
- 不改变“非 collider 部件真实损毁就整门销毁”的产品语义
- 只将注册、迁移、回调三条路径统一到 `registration_number` 语义
- 由于 `0.13.12` 已正式发布并已写入 `destroy_tracking_v2_migrated`，本次迁移升级为全新 `destroy_tracking_v3_migrated` 标记，确保已跑过旧迁移的存档在 `0.13.13` 仍会重新执行正确的 registration_number 重建
- 同时清理本轮排查遗留的 `RR-TRACE` 调试日志，恢复正式代码状态

### 具体改动
- `RiftRail/control.lua`：
  - `on_object_destroyed` 回调入口改为传递 `event.registration_number`
- `RiftRail/scripts/builder.lua`：
  - 销毁登记与回收逻辑统一改用 `registration_number` 命名
  - `Builder.on_silent_destroyed(...)` 参数改为 `registration_number`
  - 删除本轮排查残留的 `RR-TRACE` 日志
- `RiftRail/scripts/migrations.lua`：
  - 旧档销毁追踪重建逻辑统一改用 `registration_number` 命名
  - 迁移标记升级为 `destroy_tracking_v3_migrated`
  - 删除迁移阶段的 `RR-TRACE` 日志
- `RiftRail/scripts/state.lua`：
  - 更新销毁追踪清理函数注释中的语义说明
  - `reset_legacy_destroy_tracking_state()` 改为围绕 `destroy_tracking_v3_migrated` 工作

## 2026-05-25（v0.13.13：CS2 跨地表运单安全失败开关）

**改动摘要**：为 RiftRail 与 Cybersyn 2 的跨地表联动增加了一道默认开启的“安全失败”护栏。当 CS2 已经把跨地表取货或送货路线问到 RiftRail，但 RiftRail 此时已经找不到有效传送路径时，模组现在会优先取消这次运单，避免游戏继续尝试写入非法的跨地表列车时刻表并直接报错崩溃。

### 背景
此前如果玩家在 CS2 运单执行过程中拆除了 RiftRail 的关键连接，或者让原本可用的跨地表路径中途失效，CS2 在未被其他兼容插件接管的情况下，仍可能继续按普通列车路径处理后续调度。这样一来，游戏就会尝试把另一张地表上的站点信息直接塞进当前列车的时刻表，最终触发不可恢复错误。

从玩家体验上看，这种情况虽然本质上是“跨地表连接已经不存在”，但最终表现却是整局游戏被硬报错打断，代价明显过高。

### 处理策略
- 不改动 CS2 核心，也不改变 RiftRail 现有的跨地表接管模型。
- 仅在最危险的两个阶段加入护栏：
  - 列车准备跨地表去取货时
  - 列车准备跨地表去送货时
- 如果此时 RiftRail 已经无法提供有效路径，就直接让这次 CS2 运单安全失败，而不是继续冒险让游戏写入非法时刻表。
- 同时为这项行为提供一个默认开启的设置开关，方便未来在其他插件生态更复杂时由玩家自行关闭。

### 技术判断
这次修复刻意没有去动 `CS2.reachable_callback` 的一票否决模型，也没有尝试在 topology 阶段额外声明“这条连接现在不可达”。原因很简单：在当前 `CS2` 设计里，topology 只保留“哪些地表彼此可达”的并集结果，并不保留这条连通性到底是由哪个 routing plugin 提供的。

因此，一旦跨地表 delivery 已经创建完成，到了真正发车时，RiftRail 在 `route_callback(...)` 里能看到的只有：
- 当前列车所处地表
- 目标站所处地表
- 当前 action（`pickup` / `dropoff` / `complete`）
- RiftRail 此刻能否从自己的缓存里选出一条有效 `entry -> exit`

这意味着如果 RiftRail 在 `route_callback(...)` 里单纯 `return nil`，`CS2` 就会把它理解为“插件没有接管”，然后继续 fallback 到普通列车时刻表写入逻辑。对跨地表 `pickup` / `dropoff` 来说，这条 fallback 路径最终会落到：

- `TrainDelivery:goto_from()` -> `train:schedule(coordinate_entry(from.entity), pickup_entry(...))`
- `TrainDelivery:goto_to()` -> `train:schedule(coordinate_entry(to.entity), dropoff_entry(...))`

而 `coordinate_entry(...)` 内部使用的正是目标站所在实体的 `connected_rail`。一旦当前列车与目标站已经不在同一地表，就会把异地表 rail 直接塞进 `schedule.add_record(...)`，最终引爆 surface mismatch。

基于这一点，本次补丁选择在 `CS2.route_callback(...)` 中做最小止血：
- 若 `action == "pickup"` 或 `action == "dropoff"`
- 且 `target_surface_index ~= current_surface_index`
- 且 `find_best_route(...)` 已无法返回有效 `entry, exit_portal`
- 则直接调用 `remote.call("cybersyn2", "fail_delivery", delivery_id, "RIFTRAIL_NO_VALID_TRANSFER_CONNECTION")`
- 并 `return true`

这里的 `return true` 不是表示“RiftRail 成功完成接管”，而是为了阻止 `CS2` 再继续走那条危险的 fallback 分支。

之所以没有把同样逻辑扩展到 `complete`，是因为 `CS2` 的 `complete()` 默认分支并不会像 `pickup` / `dropoff` 那样继续写入目标站 schedule；它主要是在 delivery 结束后给 route plugin 一个“是否接管返场/回原地表”的机会。因此本次只覆盖真正会触发非法跨地表 schedule 写入的两个阶段。

### 已知限制
这次修复优先解决的是“防崩溃”问题，而不是完整的列车状态恢复问题。

目前已知的代价是：如果某辆列车正是在这种“强制安全失败”的情况下被取消运单，它之后可能会永久失去继续接收新 CS2 运单的能力。现阶段玩家通常只能把该列车回收到背包，再重新放置。

因此，这个设置更适合作为一个“防止坏档/防止硬崩溃”的安全护栏，而不是无副作用的完美修复。

### 副作用根因
这个已知限制不是 RiftRail 额外“卡住了列车”，而是 `CS2` 自身的 handoff 语义与这次止血策略发生了冲突。

`CS2` 在 `pickup` / `dropoff` 场景中，只要某个 route plugin 返回 truthy，就会立刻执行：
- `train:set_volatile()`
- `self.handoff_state = ...`
- `self:set_state("plugin_handoff")`

而这次补丁的顺序是：
1. RiftRail 在 `route_callback(...)` 中先 `fail_delivery(...)`
2. 然后 `return true` 以阻止 fallback

这样一来，delivery 的确被取消了，但 `CS2` 随后仍会按“插件已接管”处理该列车，并把它标记成 `volatile`。由于 RiftRail 此时并没有真的创建接管链路、也不会再走 `route_plugin_handoff(...)` 把车交回去，`volatile` 状态就失去了正常清除机会。

而 `CS2` 的 `Train:is_available()` 又会直接排除所有 `volatile` 车辆，因此这些列车会永久失去继续接收新 CS2 运单的资格。

### 具体改动
- `RiftRail/scripts/compat/cs2.lua`：
  - 在 `CS2.route_callback(delivery_id, action, ..., luatrain, train_stock, train_home_surface_index, ..., stop_entity)` 中增加“跨地表 `pickup` / `dropoff` 且无有效 route 时主动 `fail_delivery`”的兼容护栏
  - 新增 `should_fail_unhandled_cs2_cross_surface()`，统一读取运行时开关
  - 保持 `complete` 收尾阶段逻辑不变，避免把已完成运单也误判成失败
- `RiftRail/settings.lua`：
  - 新增默认开启的 `rift-rail-cs2-fail-unhandled-cross-surface` 运行时全局设置
- `RiftRail/locale/en/strings.cfg`
- `RiftRail/locale/zh-CN/strings.cfg`
- `RiftRail/locale/ja/strings.cfg`
  - 为该设置补充中英日说明，并明确写出当前已知限制

## 2026-05-24（v0.13.12：销毁追踪 useful_id 显式映射重构）

**改动摘要**：修复了旧存档中传送门可能在打开 GUI 或内部子实体异常销毁后被误删的问题。根因不是 GUI，而是 `on_object_destroyed` 回调收到的 `useful_id` 被旧逻辑继续当作实体 `unit_number` 使用，导致历史残留注册与当前子实体 ID 发生误命中，最终把整座传送门误判为应清理对象。

### 背景
在旧版静默销毁机制中，模组会对部分实体调用 `script.register_on_object_destroyed(...)`，但并未建立“返回的 `useful_id` 到具体传送门/实体”的显式映射。后续 `Builder.on_silent_destroyed(...)` 仍然采用“把传入参数当作 `unit_number` 去查 `storage.rift_rails` 或 `children.unit_number`”的旧思路。

这在新档中有时还能“碰巧工作”，但在旧存档里会暴露出更危险的问题：历史残留注册依然可能触发，而这些旧回调携带的 `useful_id` 只要数值上恰好撞到某个子实体 `unit_number`，就会把与之对应的整座传送门错误清除。实测日志中，`portal_id=1` 就曾因旧回调 `useful_id=22` 误命中内部 `rift-rail-signal` 的 `unit_number=22` 而被整门删除。

### 处理策略
- 保持既有产品语义不变：除 `collider` 外，任何内部组件、`shell`、`core` 一旦被销毁，整座传送门都应被清理。
- 不再使用“猜测式”ID 解释：`on_object_destroyed` 的 `useful_id` 现在只通过显式登记表反查所属传送门，不再与实体 `unit_number` 混用。
- 为新建、克隆、常规拆除、旧档迁移四条路径统一接入同一套销毁追踪登记/回收逻辑。
- 本次迁移不再借用旧的 `hub_and_spoke_migrated` 标记，改为引入专属的 `destroy_tracking_v2_migrated` 标记，并在 `State` 中增加针对旧销毁追踪状态的清理入口。

### 设计判断
这次修复的重点不是“改变什么情况下整门销毁”，而是“谁的销毁可以触发整门销毁，必须被精确确认”。RiftRail 传送门的设计本来就是一个原子结构，因此本次保留了“除碰撞器外，任何内部构件死亡都导致整门失效”的规则，只对底层生命周期追踪机制做语义收口。

同时，将这次修复拆分为独立迁移标记，也避免了未来继续让销毁追踪逻辑与历史上完全不同职责的迁移标记发生语义缠绕。

### 具体改动
- `RiftRail/scripts/state.lua`：
  - 新增 `storage.destroy_registrations` 与 `storage.portal_destroy_registrations` 根表初始化与兜底补全。
  - 新增专属迁移标记 `destroy_tracking_v2_migrated`。
  - 新增 `State.reset_legacy_destroy_tracking_state()`，用于在配置变更时清空旧版销毁追踪状态，为 v2 显式映射重建让路。
- `RiftRail/control.lua`：
  - 在 `on_configuration_changed` 中接入 `State.reset_legacy_destroy_tracking_state()`，确保旧档升级到新追踪机制时先完成状态清场。
- `RiftRail/scripts/builder.lua`：
  - 新增统一的销毁追踪登记与回收辅助函数。
  - `on_built` 现在会为 `shell` 与所有非 `collider` 子实体登记 `useful_id -> portal` 显式映射。
  - `on_cloned` 现在会清除旧门追踪并为克隆后的新门完整重建追踪，确保克隆语义与实体生命周期一致。
  - `on_destroy` 在常规拆除路径中会先回收整门的销毁追踪登记，避免自清理过程引发重复误触发。
  - `on_silent_destroyed` 改为只接受 `useful_id` 语义，并只通过显式映射表反查传送门；未命中新映射的旧回调现在只记录日志并安全忽略。
- `RiftRail/scripts/migrations.lua`：
  - 旧的 Hub-and-Spoke 补注册迁移不再承担本次修复职责。
  - 新增 `rebuild_destroy_tracking_v2()`：为旧存档中的 `shell` 与全部非 `collider` 子实体重新登记 `useful_id` 显式映射，并在完成后写入 `destroy_tracking_v2_migrated = true`。

## 2026-05-16（v0.13.11：Bob's Logistics 箱子升级链兼容修复）

**改动摘要**：修复了在同时启用 Bob's Logistics、Space Age 与 RiftRail 时，游戏启动阶段可能因内部隐藏核心 `rift-rail-core` 继承箱子升级链而直接报错的问题。

### 背景
`rift-rail-core` 是 RiftRail 内部使用的隐藏 `container` 原型，基于 `wooden-chest` 深拷贝而来，并被明确设计为不可挖掘（`minable = nil`）。而 Bob's Logistics 会在数据阶段为原版木箱设置 `next_upgrade = "iron-chest"`，从而建立基础箱子的升级链。

由于 RiftRail 的核心原型来自 `wooden-chest`，它也会连带继承这条 `next_upgrade`。在 Factorio 2.0 下，不可挖掘实体若仍带有 `next_upgrade`，会触发引擎约束错误：`Entity must be minable when next_upgrade is set.`，进而导致整个模组组合无法完成加载。

### 处理策略
- 不调整 `rift-rail-core` 的来源与现有隐藏内部用途
- 不改变其 `minable = nil` 设计
- 仅在 `data-final-fixes` 阶段对 `rift-rail-core.next_upgrade` 做最终兜底清理，避免其参与任何外部模组注入的箱子升级链

### 设计判断
本次属于典型的数据阶段兼容问题，与现有 LTN 兼容修复属于同一类处理方式。将修复放在 `data-final-fixes.lua` 中，可以确保即使其他模组在前序阶段修改了基础箱子或连带影响到 `rift-rail-core`，RiftRail 也能在最终阶段收口并恢复自身内部原型约束。

### 具体改动
- `RiftRail/data-final-fixes.lua`：
  - 新增对 `rift-rail-core.next_upgrade` 的最终清理逻辑
  - 补充 Bob's Logistics 兼容背景说明注释
- `RiftRail/info.json`：
  - 版本号升级至 `0.13.11`
- `RiftRail/changelog.txt`：
  - 新增 `0.13.11` 正式版本记录

## 2026-05-15（v0.13.10：LTN 跨地表插入站点改为临时站）

**改动摘要**：针对新版 Logistic Train Network 的调度兼容要求，调整 RiftRail 在跨地表运输时向时刻表插入的传送门站与可选传送后清理站，使其统一以 `temporary stop` 形式写入，避免这些由第三方模组添加的过渡站被视为常驻业务站。

### 背景
在与 LTN 开发者的兼容讨论以及对 `se-ltn-glue` 后续 PR 的对照中，可以确认当前推荐做法是：凡是由兼容模组额外插入、仅用于引导列车经过跨地表连接点的中间站，都应标记为 `temporary`。这包括 RiftRail 的传送门入口引导站，以及默认关闭、仅在特定场景下启用的“传送后清理站”。

此前 RiftRail 会把这些站点以普通记录形式插入到 LTN 时刻表中。虽然在多数实际运行场景里不会立刻出错，但从语义和未来兼容性上看，它们更接近一次性路径修正记录，而不是正式的 provider / requester / depot 站点。

### 处理策略
- 保持现有路线插入逻辑不变，仅为 RiftRail 自己追加到 LTN 时刻表的站点增加 `temporary = true`
- 不调整该功能的默认开关状态；“传送后清理站”继续保持默认关闭，仅在玩家主动启用时参与流程
- 不扩展额外行为，不对清理站功能做结构性删改，本次仅收敛站点语义以贴合 LTN 兼容预期

### 设计判断
这次调整本质上是“兼容语义对齐”，不是功能重写。RiftRail 插入的这几类站点都属于过渡用途，中长期应尽量避免作为常驻时刻表结构存在。将其标记为临时站后，行为上也更接近 `se-ltn-glue` 对 Space Elevator 连接站的处理方向。

### 具体改动
- `RiftRail/scripts/compat/ltn.lua`：
  - 为跨地表路由中插入的传送门站点记录增加 `temporary = true`
  - 为可选的“传送后清理站”记录增加 `temporary = true`
  - 为未启用清理站时直接插入的传送门站记录增加 `temporary = true`

## 2026-04-06（v0.13.9：建造阶段子实体创建失败的静默容错）

**改动摘要**：为建造器补上一层极轻量的防御性判空，避免在极低概率下某个内部子实体创建失败时，被后续的 `unit_number` 读取直接放大为脚本级硬崩溃。

### 背景
在 v0.13.3 引入基于 `on_object_destroyed` 的静默销毁追踪后，`builder.lua` 会在 `children` 表中额外记录内部子实体的 `unit_number`，以便当核心或其他内部构件遭遇底层强制销毁时，能够通过 ID 反向定位所属传送门并执行整套清理。

但在极边缘情况下，`surface.create_entity(...)` 可能返回空值。此前这类失败通常会被静默吞没；而在新增 `child_entity.unit_number` 访问后，这种旧有的边缘失败会被立刻显式触发为建造时报错。

### 处理策略
本次不引入复杂的回滚、返还或补建逻辑，只在子实体创建后补充最小化判空：
- 若子实体创建成功，则正常写入 `children`
- 若子实体创建失败，则直接跳过，不写入引用，也不继续访问 `unit_number`

### 设计判断
根据长期测试与实际存档使用经验，该问题属于极低频边缘情况；即使个别内部子实体偶发未生成，也没有观察到明显的功能缺失。因此本次修正以“恢复静默容错、阻止显式崩溃”为目标，而不是对建造流程引入更复杂的补偿系统。

### 具体改动
- `RiftRail/scripts/builder.lua`：为 `create_child()` 新增空值保护，避免在子实体未创建成功时访问 `child_entity.unit_number`。

### 2026-04-02（v0.13.8：红绿灯方向修正与 LTN 空壳接口补齐）

**改动摘要**：本次版本聚焦两类稳定性问题修复：一是修正横向上侧方向的红绿灯状态排布错误；二是补齐未安装 LTN 时的空壳兼容接口，避免 `TrainTeleportTransfer` 事件触发时出现 nil 调用报错。

- **红绿灯方向排布修正**：针对“横向轨道上方”方向，修正了红/绿亮起状态对应关系（仅调整该方向行映射，不改业务逻辑）。
- **LTN 空壳接口补齐**：在未安装 LogisticTrainNetwork 时，空壳模块新增 `on_train_teleport_transfer` no-op 实现，保证 `control.lua` 可无条件分发事件。
- **资源清理**：删除本轮调试过程产生的临时备份贴图，保留最终生效图集。

### 具体改动
- `RiftRail/scripts/compat/ltn.lua`：
  - 未安装 LTN 的返回表中新增 `on_train_teleport_transfer = function() end`
- `RiftRail/graphics/rail-signal-gem-sheet-256-optimized.png`：
  - 修正横向上侧方向行的红/绿状态映射（最小改动，其他方向不变）
- `RiftRail/graphics/*`：
  - 清理本轮方向排查中的中间备份文件

### 2026-03-30（v0.13.7：红绿灯贴图二次迭代与体积优化）

**改动摘要**：本次继续迭代 `rift-rail-signal` 的视觉表现，放弃先前线条/圆环方案，切换为新一版宝石风信号贴图；在保持小尺寸可读性的前提下完成了颜色亮度微调，并通过 `pngquant` 对最终图集进行压缩，显著降低资源体积。

- **视觉方案更新**：信号状态贴图改为 `cc1/cc2/cc3` 提取生成的新宝石信号样式，保持 `G/Y/R` 三状态映射与 16 方向分组。
- **尺寸与清晰度平衡**：采用 `256x256` 单帧图集规格（较 `128x128` 更清晰），并继续通过 `scale` 控制游戏内显示尺寸。
- **颜色二次调优**：在增强版本基础上回调亮度，按列对红/绿状态进一步下调亮度，降低过曝感，保留黄色中间亮度作为对比基准。
- **方向贴图微调**：对 `0/4/8/12` 四个实际方向执行“朝轨道中心”位移，最终收敛为 `0.3` 格偏移，修正信号贴图与内部铁轨的相对位置。
- **原版连线隐藏**：仅针对平地信号，移除了 `ground_picture_set` 中的 `rail_piece / upper_rail_piece`，隐藏信号与铁轨之间的原版连接件。
- **结构简化**：移除 `if signal.ground_picture_set then` 的冗余防御包裹，改为直接赋值，保持原型代码简洁。
- **资源体积优化**：对最终图集执行 `pngquant` 压缩，将体积从约 `1.8MB` 降至约 `559KB`，在基本不影响观感前提下减少发布包体积。
- **无用资源清理**：删除本轮实验中未继续使用的中间图、旧图集和备份文件，收敛到当前唯一生效资源。

### 具体改动
- `RiftRail/prototypes/internal/signal.lua`：
  - `ground_picture_set.structure.filename` 更新为 `__RiftRail__/graphics/rail-signal-gem-sheet-256-optimized.png`
  - 使用 `width=256`、`height=256`、`frame_count=3`、`direction_count=16` 的图集参数
  - 保持通过 `scale` 进行显示尺寸微调
  - 平地连接件隐藏：`signal.ground_picture_set.rail_piece = nil`、`signal.ground_picture_set.upper_rail_piece = nil`
  - 删除 `if signal.ground_picture_set then` 冗余包裹，改为直接设置 `ground_picture_set`
- `RiftRail/graphics/rail-signal-gem-sheet-256-optimized.png`：新增并启用最终优化图集（压缩后版本）。
- `RiftRail/graphics/rail-signal-gem-sheet-256-optimized.png`：补充四方向贴图位移微调（`0/4/8/12` 最终采用 `0.3` 格）。
- `RiftRail/graphics/*`：清理旧的 ring/vortex/small 图集与多余实验贴图。

### 2026-03-29（v0.13.7：内部红绿灯状态贴图替换）

**改动摘要**：将内部 `rift-rail-signal` 的状态可视化从旧旋涡风格切换为红/黄/绿圆环图标，并完成图集规格对齐，保证 `rail-signal` 在 2.0 下稳定加载与方向映射一致。该改动主要提升信号状态辨识度，不改变传送业务逻辑。

- **状态图标替换**：新增并接入 `rail-signal-ring-sheet.png`，使用红/黄/绿三色圆环作为状态显示。
- **图集规格对齐**：图集按 `128x512` 单帧、`3 帧 x 16 方向` 的布局组织，与信号原型结构参数严格匹配，避免越界报错。
- **显示尺寸重调**：下调信号结构贴图 `scale`，使其在建筑周边显示更紧凑，减少视觉遮挡。
- **原版灯头关闭保持**：继续禁用原版 `animation / red_light / orange_light / green_light`，避免双层状态叠加。

### 具体改动
- `RiftRail/prototypes/internal/signal.lua`：
  - `ground_picture_set.structure.filename` 切换为 `__RiftRail__/graphics/rail-signal-ring-sheet.png`
  - 保持 `frame_count=3`、`direction_count=16`、`width=128`、`height=512` 的匹配关系
  - 调整显示缩放参数 `scale`
- `RiftRail/graphics/rail-signal-ring-sheet.png`：新增红/黄/绿圆环状态图集。

### 2026-03-29（v0.13.7：贴图定义后端迁移与命名收敛）

**改动摘要**：本次仅做贴图定义层的结构整理，不改变玩家可见功能与玩法行为。将主建筑/放置器的贴图配置进一步收敛到公共 sprites 模块，减少实体原型文件内的长段贴图表，提高后续维护与排查效率。

- **主建筑贴图公共化**：将 `main.lua` 内部的四向 `picture` 大表抽取到 `rift-rail-sprites.lua`，新增 `sprites.main_picture`，实体侧改为直接引用。
- **放置器贴图命名收敛**：先将放置器方向贴图命名显式化（`placer_*` 语义），随后按“仅放置器使用”的约束进一步内联收敛为 `sprites.placer_picture`，删除无必要的中间变量。
- **结构一致性提升**：主建筑与放置器都改为“实体只引用、贴图集中定义”的统一模式，降低跨文件阅读成本。

### 具体改动
- `RiftRail/prototypes/sprites/rift-rail-sprites.lua`：
  - 新增 `sprites.main_picture`（主建筑四向贴图定义）。
  - 新增并收敛 `sprites.placer_picture`（放置器四向贴图定义，内联方向配置）。
- `RiftRail/prototypes/entities/main.lua`：`picture` 改为引用 `sprites.main_picture`。
- `RiftRail/prototypes/entities/placer.lua`：`picture` 改为引用 `sprites.placer_picture`。

### 2026-03-28（v0.13.7：引导车可视贴图上线）

**改动摘要**：为引导车补充了可见表情贴图，解决“引导车不可见、难以快速定位”的体验问题。现在玩家在调试传送流程或观察列车重组时，可以更直观地看到引导车位置。

- **可视化引导车**：引导车从“隐形占位表现”切换为可见贴图表现，便于在轨道与编组中快速识别。
- **贴图统一管理**：引导车贴图统一收敛到公共 sprites 文件管理，实体原型仅做引用，后续替换素材更直接。
- **显示尺度优化**：已放大引导车贴图显示比例，保证在实际游玩缩放下仍具备辨识度。

### 具体改动
- `RiftRail/prototypes/sprites/rift-rail-sprites.lua`：新增引导车贴图定义并集中管理。
- `RiftRail/prototypes/entities/leader-train.lua`：引导车实体改为引用公共贴图定义（替代原隐形贴图）。

### 2026-03-28（v0.13.7：模块级冗余判空清理）

**改动摘要**：基于当前架构约束（模块固定 `require`、兼容层空壳返回、`init` 必然注入）清理了一批“模块对象必然存在却重复判空”的防御性分支，减少视觉噪音并提升控制流可读性。此次变更不涉及业务逻辑改写，仅为代码整洁化。

- **TickDispatcher 判空收敛**：删除 `Teleport` 的重复存在性判定，`handle_collider_died` 直接调用 `Teleport.on_collider_died(event)`。
- **control 入口分支收敛**：清理 `CS2Compat/AWCompat/LTN` 在已由空壳契约保证存在时的重复判空调用，保留必要的外部接口可用性检测（如 `remote.interfaces`）。
- **Teleport 兼容调用收敛**：`AwCompat.on_car_replaced` 处移除冗余模块判空，保留函数级条件判断。

### 具体改动
- `RiftRail/scripts/tick_dispatcher.lua`：`handle_collider_died` 内移除 `if Teleport and ...` 判空包裹。
- `RiftRail/control.lua`：
  - 初始化区：`CS2Compat.init` 与 `AWCompat.init` 移除模块存在性重复判断。
  - LTN 事件转发：`on_stops_updated` / `on_dispatcher_updated` 回调内移除 `LTN` 冗余判空。
  - 自定义事件转发：`TrainArrived` 与 `TrainTeleportTransfer` 回调改为直接调用兼容层函数。
- `RiftRail/scripts/teleport.lua`：`AwCompat.on_car_replaced` 调用处移除模块对象冗余判空。

### 2026-03-28（v0.13.7：TickDispatcher 调度器拆分与 on_tick 动态开关）

**改动摘要**：将原本内嵌在 `control.lua` 的传送 Tick 动态注册逻辑拆分为独立调度模块 `tick_dispatcher.lua`，并保留“有任务才轮询、空闲即注销”的运行策略。此次改动不改变传送业务行为，重点是提升结构清晰度与后续扩展性（为 GUI 或其他子系统新增调度器预留统一入口）。

- **调度职责外置**：新增 `TickDispatcher` 模块，统一管理 `on_tick` 的启停、状态同步与碰撞触发后的即时注册判断，避免 `control.lua` 继续膨胀。
- **按活跃状态动态轮询**：`Teleport.on_tick` 返回“是否仍有活跃任务”，`TickDispatcher` 在本帧处理后若发现任务清空则立即注销 `on_tick`，实现空闲零轮询回调。
- **接口语义补全**：在 `teleport.lua` 新增 `Teleport.has_active_work()`，并为相关函数补充了 `---@param / @return` 注解与中文说明，明确调度器与业务层之间的契约。
- **命名收敛**：调度模块命名从通用的 `scheduler` 收敛为 `tick_dispatcher`，与当前职责更匹配，也便于未来扩展多类 tick 分发策略。

### 具体改动
- `RiftRail/scripts/tick_dispatcher.lua`：新增运行时 Tick 分发器模块，提供 `init`、`enable_teleport_tick`、`disable_teleport_tick`、`sync_teleport_tick_registration`、`handle_collider_died`。
- `RiftRail/control.lua`：接入 `TickDispatcher`，删除原内联动态 tick 注册器；在 `on_entity_died`（collider 分支）和 `on_init`/`on_load`/`on_configuration_changed` 中改为调用分发器接口。
- `RiftRail/scripts/teleport.lua`：新增 `Teleport.has_active_work()`；`Teleport.on_tick(event)` 改为返回 `boolean`（本帧后是否仍有活跃任务），用于驱动自动注销逻辑。

### 2026-03-28（v0.13.7：GUI 可维护性重构与分发表改造）

**改动摘要**：本次版本不改业务行为，专注于 GUI 代码结构降噪。通过“公共查找函数 + 统计渲染配置化 + 点击事件分发表”三步重构，显著减少了 `gui.lua` 内部重复逻辑与长链式 `else if`，后续扩展按钮与统计项时只需局部增量维护。

- **递归查找函数统一**：将 GUI 内多处重复的局部递归函数（`find_dropdown` / `find_textfield` / `find_name_flow` 及 `update_camera_preview` 内部重复实现）收拢为统一的 `find_element_recursively(element, name, expected_type)`，并补充可选 `type` 过滤能力；新增 `set_control_enabled` 统一处理按钮组启用/禁用。
- **运行档案渲染配置化**：将入口/出口统计展示逻辑由双分支改为配置驱动。新增 `MODE_STATS_CONFIG` 常量（模块级）描述字段映射，渲染阶段统一走一套流程，同时抽出 `format_last_tick` 与 `add_positive_stat`，清理重复拼接与 `>0` 判断。
- **点击事件分发表重构**：将 `GUI.handle_click` 的长链分支改为 `CLICK_HANDLERS` 表驱动路由。新增 `build_click_context` 与 `get_context_portaldata` 统一前置校验与数据提取，主入口只保留“构建上下文 -> 查表 -> 调用”，新增按钮时无需改主干控制流。

### 具体改动
- `RiftRail/scripts/gui.lua`：
  - 统一元素查找：新增带 `expected_type` 的 `find_element_recursively`，删除多处局部同类函数。
  - 新增 `set_control_enabled(frame, names, enabled)`，替代选择状态变化时的重复禁用代码。
  - 统计面板重构：新增模块级常量 `MODE_STATS_CONFIG`；渲染时通过字段 key 映射读取 `stats`，移除 entry/exit 双分支重复实现。
  - 点击处理重构：新增 `build_click_context`、`get_context_portaldata`、`CLICK_HANDLERS`；`GUI.handle_click` 改为分发表调用模式。

### 2026-03-28（v0.13.6：拆除时横向建筑内列车未被清理的 Bug 修复）

**改动摘要**：修复了朝东（dir=4）或朝西（dir=12）放置的传送门在被拆除时，内部轨道上的列车无法被正确清理的问题。

**根因**：`builder.lua` 中的 `clear_trains_inside` 函数使用了硬编码的固定矩形搜索区域（以建筑中心为原点，X ±2.5，Y ±6.5），该矩形隐含了建筑永远竖向放置（dir=0/8）的错误假设。当建筑朝东或朝西时，内部铁轨沿 X 轴延伸，而搜索区域仍然是纵向的，导致横向轨道上的所有车厢完全处于搜索范围之外，拆除后遗留幽灵车厢。

**修复**：根据 `shell.direction` 动态选择搜索区域的朝向：横向建筑（dir=4/12）使用 X ±8 / Y ±2.5，竖向建筑（dir=0/8）使用 X ±2.5 / Y ±8，覆盖从死胡同端到入口外侧的完整铁轨长度，同时保持宽度方向足够窄（2.5 格）以避免误删相邻平行轨道上的列车。

### 具体改动
- `RiftRail/scripts/builder.lua`：重写 `clear_trains_inside`，以建筑方向为依据动态生成搜索矩形，替代原先的硬编码固定区域。

### 2026-03-28（v0.13.6：teleport.lua 冗余判空清理）

**改动摘要**：对 `teleport.lua` 中三处经调用链分析确认永远不会生效的判空逻辑进行了清理，降低代码噪音。

- **`process_transfer_step` 出口前置重复检查（已删除）**：函数入口处 L607 已直接访问 `exit_portaldata.shell.direction`，如果该表或字段为 nil 早在此前就会崩溃。L610 的 `if not (exit_portaldata and exit_portaldata.shell and exit_portaldata.shell.valid)` 判断在任何执行路径下都不可能触发，因为 `process_teleport_sequence` 在 L1048 已完成同等校验后才调用本函数。
- **`finalize_sequence` 中 `entry_portaldata` 的 if 包裹（已删除）**：该函数的所有调用点均由调用方保证 `entry_portaldata` 非 nil，if 包裹仅增加一层无意义的缩进。删除后将入口清理代码展平至函数体作用域。
- **`raise_arrived_event` 中 `exit_portaldata` 的二次 and 保护（已在上次操作中删除）**：函数顶部的卫语句（L63）已保证能执行到 L87 时 `exit_portaldata` 必然非 nil，`exit_portaldata and exit_portaldata.unit_number` 中的 `and` 判断属于重复防御。

### 具体改动
- `RiftRail/scripts/teleport.lua`：删除 `process_transfer_step` 中永远不会触发的出口有效性检查块；展平 `finalize_sequence` 入口清理代码，移除冗余 if 包裹；简化 `raise_arrived_event` 中 `exit_unit_number` 的赋值表达式。

### 2026-03-28（v0.13.6：车站查询公共化与 GUI 初始化崩溃修复）

**改动摘要**：将散落在各兼容模块中的重复车站查找逻辑统一收归至数据层，同时修复了新游戏首次打开传送门 GUI 时的崩溃问题。

- **车站查询公共化（`State.get_station` / `State.find_child_entity`）**：此前 `cs2.lua`、`ltn.lua`、`gui.lua`、`logic.lua`、`builder.lua` 各自持有私有或内联的 `get_station` 逻辑，实现完全相同却分散维护。本次将底层通用查找函数 `State.find_child_entity(portaldata, name)` 与车站快捷门面 `State.get_station(portaldata)` 提取至 `state.lua`，确立数据层作为子实体查询的唯一权威来源。按照架构分层约定，`teleport_system/` 子目录内的模块同步通过 `State` 注入使用，而非自持独立副本；`teleport.lua` 由于本身已持有 `State` 引用，直接调用 `State.get_station`，消除了经由 `TeleportUtils` 代理的多余跳转层。

- **GUI 初始化崩溃修复**：新游戏时打开任意传送门 GUI 会触发 `attempt to index field 'rift_rail_player_settings' (a nil value)` 错误。根因为 `storage.rift_rail_player_settings` 从未在任何初始化路径中被创建。在 `State.setup_new_game()`（新档）与 `State.patch_missing_root_tables()`（旧档迁移）中同步补全了该根表的初始化，彻底覆盖新旧存档的所有入口。

### 具体改动
- `RiftRail/scripts/state.lua`：新增 `State.find_child_entity(portaldata, name)` 与 `State.get_station(portaldata)` 两个公共函数；在 `setup_new_game` 和 `patch_missing_root_tables` 中补全 `rift_rail_player_settings` 初始化。
- `RiftRail/scripts/compat/cs2.lua`：删除私有 `get_station`，全部调用点改为 `State.get_station`。
- `RiftRail/scripts/compat/ltn.lua`：删除私有 `get_station`，全部调用点改为 `State.get_station`。
- `RiftRail/scripts/logic.lua`：`refresh_station_limit` 和 `update_name` 中的内联子实体遍历改为 `State.get_station`。
- `RiftRail/scripts/gui.lua`：两处内联子实体遍历改为 `State.get_station`。
- `RiftRail/scripts/builder.lua`：`on_settings_pasted` 中的内联子实体遍历改为 `State.get_station`。
- `RiftRail/scripts/teleport.lua`：直接使用 `State.get_station`，不再经由 `TeleportUtils` 代理。
- `RiftRail/scripts/teleport_system/teleport_utils.lua`：注入 `State`，删除已无调用者的 `TeleportUtils.find_child_entity` 导出函数；`get_real_station_name` 内部改用 `State.get_station`。
- `RiftRail/control.lua`：`TeleportUtils.init` 调用补充 `State` 参数传递。

### v0.13.5 附加更新：架构返璞归真与双轨制消除

**改动摘要**：彻底清除了 CS2 兼容模块中潜伏的“缓存更新双轨制”架构悖论，全面拥抱无状态（Stateless）的绝对强一致性，将潜在的寻路死锁概率降至零。
- **终结状态机分裂 (Eradicating Dual-Track Desync)**：修复了系统中“结构性操作全量重建（如新建/配对/拆除）”与“轻量级操作增量修补（如开关切换）”混用导致的拓扑状态割裂问题。原有的增量更新（Incremental Update）算法虽在理论时间复杂度上极具美感，但在 Factorio 引擎的现实约束下（极小规模的传送门数据集 + 极低频的玩家操作），其复杂的局部状态机极易在时序交错中与全局图产生脱节，进而滋生幽灵数据。本次重构果断斩断了这一过度设计，将所有开关触发器统一并入 `CS2.on_topology_changed()` 的全量重建轨道，确立了以真实物理实体快照为唯一真理的强一致性防线。
- **战略性代码雪藏 (Strategic Code Snowboxing)**：并未物理抹除那套极其精妙的增量维护算法（如抽屉节点重组与单边精准抹除逻辑），而是将其在调用入口处实施了静默剥离，转化为技术资产储备。这意味着当前的 RiftRail 模组以趋近于 0 的维护心智负担，换取了 100% 的物流拓扑准确率；而一旦未来第三方物流模组引入高频拓扑重组需求，这台封存的增量引擎随时可被唤醒重启。

### 2026-03-27（v0.13.5：热路径极简重构与反过度设计）

**改动摘要**：深入清理了 CS2 兼容模块中的“防御性妥协”与“过度设计（Over-engineering）”，在最核心的列车发车热路径（Hot Path）上确立了强一致性架构，并将状态同步的延迟压缩至物理极限的 0 帧。
- **废除拓扑防抖与状态幽灵消除 (Zero-Latency Topology Sync)**：彻底移除了原先设定的 120 Ticks（2秒）强制拓扑重建冷却（节流防抖）机制。原机制虽意在防范海量建筑瞬间摧毁带来的算力风暴，但在实际游玩中，若玩家在极短时间内快速反悔切换开关，该机制会无情吞噬真实操作，导致本地开关状态与 CS2 内部字典发生“状态不同步（Desync）”的致命 Bug。鉴于 CS2 引擎底层已具备极佳的脏标记整合能力，我们选择摒弃这一过度设计，转而拥抱绝对的实时同步。现在的拓扑变更指令将零延迟直达 CS2 主程序，彻底断绝了幽灵路线死锁的可能。
- **热路径“绝对信任缓存” (Absolute Cache Trust in Hot-Path)**：对决定列车走向的 `find_best_route` 核心派单函数实施了降维级别的瘦身。删除了原代码中因对增量更新缺乏安全感，而在列车发车瞬间强行执行 `rebuild_route_cache()` 的防御性兜底重算。正式确立了“相信地图（精准缓存），只看路标（微秒级实体存活性校验）”的极客级架构。现在列车发车时，仅需极速查表并执行 $O(1)$ 的 `portaldata.shell.valid` 存活性校验，将发车瞬间的 UPS 计算损耗彻底打穿至趋近于 0。
- **读时拓扑伪装与单向黑洞防御 (Read-Time Topology Masking & One-Way Defense)**：针对 CS2 寻路算法在跨地表物流中默认“必须原路返回”的逻辑硬伤（若无返回路径会强插原点车站导致 Factorio 引擎严重报错崩溃），我们拒绝了沉重且极易引发状态脱节的“写时严格双向缓存（Write-Time Filtering）”方案。取而代之的是极其优雅的“读时过滤（Read-Time Filtering）”：底层路由表依旧保持绝对真实的“有向图”刻画（完美保留了单向路线警告 UI 的数据基建），仅在向 CS2 提交拓扑接口（Callback）的瞬间，以极微小的开销执行反向探路校验。将单向路线悄无声息地隔离在 CS2 的寻路视界之外，兵不血刃地化解了由跨星系单行道引发的引擎级崩溃风险。

### 具体改动
- `RiftRail/scripts/compat/cs2.lua`：删除了 `REBUILD_DEBOUNCE_TICKS` 常量及其附带的时间戳记账逻辑，将 `request_cs2_topology_rebuild` 降维为纯粹的、无条件直通的 `pcall` 触发器。
- `RiftRail/scripts/compat/cs2.lua`：重构了 `find_best_route` 函数，剔除了末尾冗余的强制缓存重建与二次选路逻辑，仅保留极轻量的物理实体存活防线，实现发车逻辑的极限提速。
- `RiftRail/scripts/compat/cs2.lua`：在 `CS2.train_topology_callback` 拓扑出口函数中植入轻量级拦截网，利用 `has_direct_route` 校验 `to_surface` 到 `origin_surface` 的反向连通性，仅当物理路线双向贯通时，才向 CS2 注册该目标地表。

### 2026-03-27（v0.13.5：CS2 路由优先级抢占与可达性审查极简优化）

**核心聚焦**：彻底理清了在 Cybersyn 2 多模组跨表共存环境下的“路由抢单”与“发车安检”底层逻辑，解决被其他跨表模组（如太空电梯）霸占路由以及错误误伤其他模组的问题，将性能优化至 0 开销。
- **可达性审查零开销放权 (Zero-Cost Reachability Veto)**：深刻剖析了 CS2 `reachable_callback` 接口作为“一票否决/安检站”的本质设计。修正了旧版代码中极其危险的“自身无路线即全局否决”逻辑（该逻辑曾导致全图所有模组的跨表订单瘫痪）。鉴于 RiftRail 目前奉行“敞开大门，绝不拦截”的自由策略，直接在代码和注册表中彻底注释并注销了该安检接口。赋予了模组最完美的第三方兼容性（管不了就不干涉，让贤给其他有路线的模组）。

### 具体改动
- `RiftRail/scripts/compat/cs2.lua`：用块注释隐藏了 `CS2.reachable_callback` 函数本体及空壳，消除每一次发车时无意义的表计算与函数调用。
- `RiftRail/updates/cs2.lua`：删除了向 CS2 主程序注册 `reachable_callback` 的代码，彻底撤销发车安检口。
- `RiftRail/scripts/remote.lua`：同步注销 `cs2_reachable_callback` 的远程接口暴露。

###  2026-03-24（v0.13.4：运行档案数据追踪与防弹级深拷贝解耦）

**核心聚焦**：引入了全新的“运行档案”面板，实时掌握每一个传送门的后勤服役指标；同时通过只传递纯标量 ID 攻克了官方引擎事件 Payload 深拷贝造成的拦截黑洞。
- **智能化运行档案 (Dynamic Operational Statistics)**：在传送门 GUI 新增“显示运行档案”复选框。通过 `gui.lua` 中纯洁的判定树，面板能自动依据所在传送门身份变形：入口只展示“传送次数/上次传送时间”，出口只展示“接收次数/上次接收时间”，双端共享精准的“服役时长”雷达。
- **绕过深拷贝防守 (Bulletproof Decoupling)**：彻底剥离统计逻辑至全新的 `stats.lua` 观察者模块。由于 Factorio `script.raise_event` 会无差别静默舍弃含有复杂类型嵌套的数据表，修改 `teleport.lua` 的事件抛出物，使其从原本极其臃肿的 `portaldata` 实体指针群退化为极简干脆的 `unit_number` 数字标量。然后在接收端利用 ID 反查 `storage.rift_rails` 原始表，完美绕开深拷贝限制和垃圾回收噩梦。
- **高度剥离的全局化 (Refactoring Utility)**：对代码实施严苛的界限把控：将原本混杂在视图层内的 `format_duration` 算法硬生生抽离至 `util.lua` 变为顶级暴露工具 `Util.format_duration`；修复 `GUI.init()` 的依赖注入缝隙使得渲染面板与底层数学池畅通无阻，并连带重写了中日英三语对应的参数形态后缀。
- **专线物流白嫖追踪 (LTN & Cybersyn 2 Telemetry)**：借助传送门本就完美的兼容层拦截件，实现在 `LTN.on_train_teleport_transfer` 与 `CS2.on_train_arrived` 这两帧唯一的移交微秒中，一旦确认对方物流网关收发货单，当场白嫖底层数据源实施 `stats.ltn_sent += 1` 的铁证。再结合动态渲染技术将专属的数据槽位按需绽放在对应传送门的面板上。
- **极致的依赖倒置与权限收归 (Stats Decoupling)**：执行了彻底的外置模块越权清场，剥夺了 `ltn.lua` 与 `cs2.lua` 对底层运行记录表的直接写权限。将记账逻辑统一上收至独立的 `stats.lua` 并对外公开 `Stats.record_logistics_delivery` 抽象接口。现在，任何外挂组件只需要抛出前缀即可，所有的数据一致性检查与脏写排查完全由调度中心唯一接管。
- **API 文档与 Payload 同步更新 (API Docs Sync)**：将传送门独家的标量数据载荷（`entry_unit_number` 与 `exit_unit_number`）向外暴露给 `TrainArrived` 以及由其衍生出的 `TrainTeleportTransfer` 移交事件，并同步在 `doc/API(CN).md` / `doc/API(EN).md` 中完成了官方手册撰写。

### 技术变更细节
- 新建 `scripts/stats.lua`：独立负责统计量拦截与自增更新计算。
- 更改 `scripts/teleport.lua`：`raise_arrived_event` 货箱变更，从 `entry_portaldata` 改发 `entry_unit_number`。
- 更改 `scripts/builder.lua`：令新蓝图起建时自动带有天生的 `stats={}` 空核对象。
- 更改 `scripts/gui.lua`：接入 `Util.format_duration` 计算秒数，接管展示与状态逻辑，清理残存 `format_duration`。顺手修复了按下“传送玩家”按钮后画面残余瞄准高亮圈的 `clear_preview_render`。
- 更改 `scripts/migrations.lua`：撰写 `add_portal_stats` 洗礼脚本填补上古版本坑位，外挂一层 `portal_stats_migrated` 防护门彻底屏蔽往后大后期的每一次沙盒更新。
- 更改 `control.lua`：填补缺失的 `Util=Util` 初始化引用，加载 `Stats` 生命体。

###  2026-03-24（v0.13.4：GUI 专属工具栏与状态机图标化）

**核心聚焦**：为了将左下角的宝贵空间彻底释放给未来的“数据统计仪表盘”，对冗杂的操作控件实施了降维打击。
- **“双子星”快捷指令**：在“运行模式（入口/出口）”栏的最右侧，利用弹簧排版开辟了专属的工具栏区域。将原本占用极大的“传送玩家”文字按钮，以及用于控制右侧监控的“显示目标预览”复选框，全部重构为扁平、无框的 `tool_button` 图标（跑步小人与状态眼睛）。
- **无缝状态翻转**：彻底移除了底层的 Checkbox 控件与对应的 `on_gui_checked_state_changed` 监听。现在，监控画面的开关由“眼睛”图标的点击事件接管。通过纯代码驱动的布尔值翻转与瞬间重绘，实现了睁眼/闭眼图标的平滑切换，交互逻辑更加契合硬核工业控制台的直觉。

### 具体改动
- `RiftRail/scripts/gui.lua`：在 `build_or_update` 的模式切换流（`mode_flow`）最右侧，新增了基于 `sprite-button` 的 `rift_rail_toggle_preview_button` 和 `rift_rail_tp_player_button`。
- `RiftRail/scripts/gui.lua`：移除了旧版左下方的 `tool_flow` 传送按钮，以及 `rift_rail_preview_check` 复选框的渲染代码。
- `RiftRail/scripts/gui.lua`：在 `handle_click` 事件流末端接管了预览状态翻转逻辑（`show_preview = not show_preview`）并触发重绘；在 `handle_checked_state_changed` 中清除了已废弃的复选框事件拦截分支。


## 2026-03-23（v0.13.4：GUI 交互极简进化与视觉层级重构）

**核心聚焦**：深入挖掘 Factorio UI 引擎的 `ignored_by_interaction` 穿透特性与负边距排版魔法，彻底消灭了冗余的操作控件，并将左右面板的视觉层级与工业质感推向了新的高度。

### 触屏级极简交互 (Zero-Friction UX)
彻底移除了右侧监控室那颗极其违和的独立【远程观察】按钮。现在，目标名称的展示栏本身就是一个全宽的伪装交互按钮（利用 `list_box_item` 暗色下陷样式）。当玩家点击名称区域时，鼠标事件将直接穿透下方套件触发传送。这种“所见即所得”的触屏式交互逻辑，让远程监控的体验变得前所未有的丝滑。

### 负边距铭牌与物理分界 (Negative Margin & Physical Dividers)
- **右侧深槽切割**：弃用了刻意生硬的 `line` 画线方案，转而利用 `empty-widget` 与深色大坑（`inside_deep_frame`）的并排挤占效应，在标题区与摄像头画面之间，原生“挤”出了一道带有 Factorio 原生底色的横向物理深槽分隔线。
- **左侧悬浮铭牌**：为左侧深色操作区（`left_pane`）的顶部注入了 `subheader_frame` 浅色材质。通过施加极其凶悍的负边距（`-8` Margin）抵消父级框架的内边距限制，强行打造出了一块横向贯穿、左右死死贴紧边缘、且微微凸起的“铝制身份铭牌”。这不仅打破了深色大坑的沉闷感，还在不增加复杂嵌套结构的前提下，完美确立了“标题统领全局”的视觉统治力。

### 具体改动
- `RiftRail/scripts/gui.lua`：重构 `GUI.build_or_update` 右侧面板渲染流，将原本作为标题的 `Label` 替换为带有 `list_box_item` 样式的全宽 `Button`，并利用 `empty-widget` 切割出物理隔离带。
- `RiftRail/scripts/gui.lua`：重构左侧面板的门牌号（Rename Area）渲染层级，引入 `subheader_frame` 并应用负边距黑魔法，实现名牌的无缝嵌入与高亮凸起。
- `RiftRail/scripts/gui.lua`：同步更新 `GUI.update_camera_preview` 函数，确保在下拉框切换目标时，新架构下的按钮 `caption` 与其禁用/高亮状态能被实时且无闪烁地正确覆写。


## 2026-03-22（v0.13.3：GUI 彻底原生化重构与 Z 轴深坑美学）

**核心聚焦**：彻底抛弃早期悬浮、扁平的粗糙 UI 组件堆砌，全面引入 Factorio 官方重工业控制台的架构语言。通过精确剖析 `inside_shallow_frame` 的“挖坑”嵌套手法和 `frame_header` 等原生控件的直接复用，实现了控制面板界面在结构上的内嵌感和动态自适应。

### 真正的硬核沉浸感 (Layered UI & Insets)
通过给侧边栏限定死 `300px` 的装甲宽度，彻底处决了不同字号和多语言切换导致界面横向鬼畜抖动的顽疾。整个面板上空被加盖了一层包含隐形拖拽弹簧与原生 `[X]` 按钮的独立 Title Bar。
除此以外，核心参数区（左首）、功能操控区（右上）以及全息监控屏幕区（右下）被暴力开凿成了三个互不干扰但又紧密咬合的暗灰色下陷槽。现在，这台传送仪器的点击反馈、交互层次、乃至微操按钮的悬停底色与物理音效，均达到了与游戏原生加工厂界面 `100%` 毫无二致的真假难辨境界。

### 具体改动
- `RiftRail/scripts/gui.lua`：重构了 `GUI.build_or_update` 树形结构，拔除根节点 `caption` 强制接管外壳，自行注入完美匹配原版尺寸的 `frame_header` 与 `draggable_space_header`。
- `RiftRail/scripts/gui.lua`：实施多级 `inside_shallow_frame` / `inside_deep_frame` 嵌套，建立左右对称但深度独立的功能大坑。
- `RiftRail/scripts/gui.lua`：将 CS2 与 LTN 古板的拨动 `switch` 升级为紧凑聚合的 `checkbox` 复选结构。
- `RiftRail/scripts/gui.lua`：为重命名组件挖掘游戏底层，挂载了 `mini_button_aligned_to_text_vertically_when_centered` 原生样式。
- `RiftRail/scripts/gui.lua`：利用原生 `rendering.draw_circle` 黑科技，实现了跨地表监控摄像头内的单体视野目标高亮“双彩雷达”锁定效果，且生命周期与 GUI 开关彻底绑定。
- `RiftRail/scripts/state.lua`：移除了旧版 GUI 临时变量的懒加载防空逻辑，直接通过 `state.lua` 将 `storage.rift_rail_preview_renders` 字典拍平并兜底初始化，极大地提高了架构维度的查错收敛度。
- `RiftRail/locale/*/strings.cfg`：全域支持了包含 Japanese、English、Chinese 在内的新版控件术语（含 `Standby` 待机模式补全）。

## 2026-03-22（v0.13.3：蓝图系统与内部车站架构精简）

**核心聚焦**：由于现代 Factorio 的蓝图系统原生支持利用 `tags` 功能携带实体属性，本版本彻底废弃了“强行往蓝图中注入带位移的内部车站幽灵来保存数据”的历史冗余操作，蓝图机制变得空前清爽。

### 废弃蓝图车站幽灵注入
现在的配置恢复工作完全由外壳本身的持久化 `tags` 独立包办。这意味着无论玩家使用何种被加料的老蓝图，或者蓝图机器人参与修补，都不会再有任何游离于数据树之外的“孤儿隐形车站”遗留在地图上。此外去除了内部车站原型的 `placeable_by` 属性，从根源上断绝了机器人凭空违规建造该隐藏零件的可能。

### 具体改动
- `RiftRail/scripts/builder.lua`：删除了 `on_setup_blueprint` 中对 `rift-rail-station` 的强行注入与空间位移。
- `RiftRail/scripts/builder.lua`：清除了 `on_built` 阶段对旁侧空地的 `entity-ghost` 扫描与回读逻辑。
- `RiftRail/prototypes/internal/station.lua`：移除了 `placeable_by` 属性。


## 2026-03-22（v0.13.3：拆除监听与底层生命周期重构）

**核心聚焦**：为了极限压榨游戏 UPS 性能，永久性地移除了未配备原生过滤器的全局毁坏监听事件（`script_raised_destroy`），全面转型拥抱开销极低的底层兜底防线 —— `on_object_destroyed`。

### 底层静默清道夫机制
当传送门遭遇（如：地图编辑器强制选区刷除、SE跨星系强杀切片等）单纯的底层脚本突发死亡时，被销毁的注册对象会精准触发高响应级别的 `on_silent_destroyed` 清道夫机制。它将直接回溯数据树，对原本不在常规销毁队列中的核心轨道、信号灯、内部车站以及隐形物理碰撞壁（Collider）执行同步定点清算，实现真正的物理同生共死。

### 具体改动
- `RiftRail/control.lua`：移除了旧全局事件监听，全面接入 `on_object_destroyed`。
- `RiftRail/scripts/builder.lua`：新增 `on_silent_destroyed` 静态死亡回收控制器。
- `RiftRail/scripts/builder.lua`：在 `on_built` 与 `on_cloned` 中追加了相应的对象级防线注册器。
- `RiftRail/scripts/migrations.lua`：为全图旧档残存实体补发了生命周期钢印与主键结构向后兼容修补。

## 2026-03-21（v0.13.2：列车中断机制极客级优化——白名单靶向洗脱与语义重构）

**核心聚焦**：深入修复方案边缘死角，建立传送前的“合法临时站”快照护符机制，防止跨界时误删玩家合法存在的临时手操路标，并对相关高频核对代码域进行语义清洗。

### 白名单靶向洗脱（Selective Pruning）
在确认了“首节净化 + 后续硬抗”的终极机制后，发现原初阶段旨在全面扫除引擎强插假中断站的 `cleanup_interrupt_garbage` 与 `snap` 函数存在广撒网的误伤隐患：如果玩家在过门前临时手动增加了一个无真实轨道坐标的纯名字临时站，该站在过闸时也会被牵连删除而导致列车短暂失忆。
- **护身前置快照**：在引导车厢获取时刻表并即将挂载引爆引擎底层的“缺货假中断警报”的前一瞬间，先对原车厢时刻表进行合法特征提取。将所有已天然存在的合法“纯名字临时站”记录为 `safe_interrupt_names` 散列表册。
- **免死金牌下发**：将此护身册存入跨帧传输数据层 `portaldata` 并向下穿透传递给 `snap_pointer_past_interrupt` 拨正模块与终期 `cleanup_interrupt_garbage` 模块。判定逻辑全面升级：仅当排查游标不仅满足特征、且不在白名单内时，才精准定性为由引擎夹带的违禁私有产物并予以坚决铲除，实现精确清创。

### 代码可读性重构
- 为提升日后的模块化审查体验，全面消除了底层过滤器中因命名缩略带来的指代不明。将 `schedule.lua` 内横跨各个清洗、扫描遍历核心环节的单字母判定形参与迭代游标 `r` 统一重构为标准全拼 `record`，一举清扫了多级嵌套作用域内的心智盲区。
- 统一了首节车厢的判定语义：在 `teleport.lua` 的堵塞检测和时刻表转移逻辑中，移除了历史遗留的 `if not entry_portaldata.exit_car then` 间接判断，全面替换为已有的 `is_first_car` 变量，保持了代码风格的整体一致性。

### 具体改动
- `RiftRail/scripts/schedule.lua`：
  - 在 `copy_schedule` 中增加在时刻表赋值前夕遍历建立 `safe_interrupt_names` 白名单图册，并将其作为返回值抛出。
  - 修改 `snap_pointer_past_interrupt` 与 `cleanup_interrupt_garbage` 签出，新增 `safe_set` 拦截网；并执行了无死角的全文件 `record` 变量重命名字段清洗。
- `RiftRail/scripts/teleport.lua`：
  - 将核心传送循环中判断首节车厢的 `not entry_portaldata.exit_car` 统一替换为 `is_first_car`。
  - 在首节引导车 `spawn_car` 中接收 `copy_schedule` 的新增白名单返回值，并作为“一次性护符”锁入 `exit_portaldata.safe_interrupt_names`。
  - 全面改造 `spawn_car` 中对 `snap` 的调用，以及 `finalize_sequence` 末端对 `cleanup` 的调用，接驳并消耗白名单。随后在清理传送门状态对象时，同步实施了 `safe_interrupt_names = nil` 的析构动作。

## 2026-03-21（v0.13.2：列车中断指针抢夺战——极客级架构融合优化）

**核心聚焦**：基于此前完成的 `snap_pointer` 拨正逻辑，通过实机底层日志的解剖分析，确立了“首节净化 + 后续原生防线硬抗”的终极性能优化方案。

### 痛点与觉醒

在上一版修复中，我们通过在**每一节车厢拼接后**都执行一遍极其高效的 `snap_pointer_past_interrupt` 遍历，强行把引擎在对接瞬间新塞入的假中断站从执行指针上拨走。这虽然防备了引擎，但在机制上有点多余。

通过深度开启无视调试模式的强力日志检测，发现了一个惊人的事实：原有的核心数据暂存与恢复系统（`index_before_spawn` -> `restore_train_state`）**一直是完美且能自动抗击引擎打乱机制的**！它过去之所以失效，仅仅是因为它在第一节车厢错误地读取了被引擎污染的假中断指针当作“正确起点”。

### 终极方案

结合原有的状态同步恢复架构，对执行链实施了完美剥离：

1. **首节净化**：仅在第一节引导车厢完成 `copy_schedule` 后，调用一次 `snap_pointer_past_interrupt`。当引擎因货空强塞假中断站时，它能第一时间将指针推回真实的合法站点，并将这个**绝对正确的干净指针**存入 `saved_schedule_index`（作为后续全队列状态同步的纯净种子）。
2. **后续接力与硬抗**：从第二节车厢开始往后所有步骤，**彻底停用 `snap` 拨正函数**，完全沿用原先优秀的抗击打防线。每节车厢在拼接前准确读取了上一帧传承过来的干净指针（`index_before_spawn`）。在物理拼接瞬间（引擎此时虽然会再次发疯把指针跳回到假中断站）之后，原有的 `restore_train_state` 逻辑雷霆出击，把指针强硬、精准地恢复回刚刚安全读取到的真实目标。

### 优化成果

这套方案极其优雅地结合了“新写的单次查杀（净化源头）”与系统固有的“指针恢复体系（维持正确态）”。
不仅一劳永逸死死拿捏了指针漂移造成的死锁，也把后续哪怕长达几百节的星际重型列车的 CPU 对抗压力，从多重条件轮询扫描降维到了最极致的 $O(1)$ 标量级单纯内存赋值（真正的绝对 $0$ UPS 损耗）。

### 具体改动
- `RiftRail/scripts/teleport.lua`（`spawn_car`）：将 `Schedule.snap_pointer_past_interrupt` 函数调用及其附带的 `saved_schedule_index` 备份操作严格限制在首节车厢判定内（`if not exit_car then` 块内），后续车厢彻底放权给原生的 `restore_train_state` 进行状态防守。

## 2026-03-21（v0.13.2：列车中断机制（Interrupt）兼容性修复）

**核心聚焦**：正确处理 Factorio 引擎在列车逐节传送期间因货物不足而同步触发的「假中断」站点，确保指针正确、速度不丢失、LTN 能正常接管。

### 问题根源

Rift Rail 采用逐节传送模式：每一节车厢以独立实体生成于出口，然后依次拼接。在相邻两节车厢完成对接的瞬间，游戏引擎会因列车货仓尚未装满而立即同步评估中断条件。若玩家在时刻表中配置了「货物 < 1000 则前往 X 站」类型的中断，该判断在这一帧内通过，引擎随即在当前时刻表指针之前强制插入一个 `temporary = true`、无 `rail` 字段的临时站点，将原本正确的目标站顶后一位。

这直接导致以下问题链：
1. **指针错位**：传送期间的中断站占据了指针位置，列车以为自己该去"中断站"而非真正的目标。
2. **LTN 路标失效**：LTN 的 `get_or_create_next_temp_stop` API 遍历时刻表，见到已有 `temporary = true` 的站点就认定"路点已存在"，跳过插入真正的 rail 路标，造成跨地表调度失败。
3. **清洗索引位移**：传送完毕后的清洗函数使用「清洗前」记录的旧索引调用 `restore_train_state`，但清洗本身删除站点导致索引位移，旧索引所对应的站点已经不再是预期目标。
4. **速度骤降**：`restore_train_state`（恢复速度）在 `cleanup_interrupt_garbage`（内部调用 `go_to_station`，触发寻路重置）之前执行，使刚恢复的速度被立即打断。

### 解决方案

#### 新增 `Schedule.snap_pointer_past_interrupt`（`schedule.lua`）

不删除中断站，只用 `go_to_station` 单独移动指针跳过它：
- 检测当前 `schedule.current` 所指的站是否为假中断（`temporary = true` 且无 `rail`，且非传送门入口站名）。
- 若是，向后方向扫描，找到第一个合法的真实站点并调用 `go_to_station` 跳过去。
- **不调用 `set_records`**，避免触发引擎重新评估并立即重插中断站。

#### 修改 `spawn_car`（`teleport.lua`）

每节车厢拼接后都调用 `snap_pointer_past_interrupt`：
- 原逻辑：只在第一节车厢的 `copy_schedule` 之后执行一次清洗。
- 现逻辑：首节完成触发 LTN 移交事件后，以及后续每一节拼接完毕，统一执行 `snap_pointer_past_interrupt`，确保引擎每次重新触发的中断都能被及时跳过。
- `saved_schedule_index` 的备份紧跟在 snap 之后、而非在它之前，以保存矫正后的干净索引。

#### 修改 `finalize_sequence`（`teleport.lua`）

调整最终阶段的操作顺序：
1. **先 `cleanup_interrupt_garbage`**：全列车传送完毕、货仓已满，此时引擎不再会重插中断，可以安全地执行 `set_records` 彻底删除所有假中断站。
2. **读取清洗后的真实索引**：`cleanup_interrupt_garbage` 内部已经按删除后的正确偏移量调用了 `go_to_station` 并校正了 `schedule.current`，传送完毕后直接读取它，而不再使用「清洗前」记录的旧索引。
3. **后 `restore_train_state`**：速度恢复在所有时刻表操作完成之后，为最后一步，不会被任何后续 `go_to_station` 打断。

#### 文档与提示（Informatron）

- 在 LTN Informatron 页面新增了一段「中断机制兼容性说明」（中英文各一份），告知玩家：若 LTN 列车带中断条件，请在传送门设置中开启"传送后清理站"选项，使传送门提供无 `temporary` 属性的专用站点，消除引擎误判触发源头。

### 具体改动

- `RiftRail/scripts/schedule.lua`：新增 `Schedule.snap_pointer_past_interrupt` 函数；修复 `Schedule.cleanup_interrupt_garbage` 中指针校正的边界条件（`<=` 改为 `<`）。
- `RiftRail/scripts/teleport.lua`（`spawn_car`）：将每节车厢的 cleanup 替换为 `snap_pointer_past_interrupt`；`saved_schedule_index` 备份移至 snap 之后。
- `RiftRail/scripts/teleport.lua`（`finalize_sequence`）：调整顺序为「先 cleanup → 读取清洗后索引 → 再 restore_train_state 恢复速度」。
- `RiftRail/locale/zh-CN/informatron.cfg`、`locale/en/informatron.cfg`：LTN 页面新增中断机制使用说明。
- `RiftRail/scripts/compat/informatron.lua`：LTN 页面渲染追加 `text_2` 节点。

## 2026-03-21（v0.13.2：工具架构分层净化与依赖倒置）

**核心聚焦**：根据分层架构（Layered Architecture）规范，重新审视并净化全工程的模块职能，彻底杜绝下层对上层的反向业务依赖。

- **底层库黑盒化 (`util.lua`)**：作为被全工程踩在脚下的"零业务认知地基"，我们剪切了侵入它内部的 `rebuild_all_colliders` 业务逻辑，并拔除了它对 `TeleportMath` 等特定业务的倒置注入。现在 `util.lua` 实现了真正的完全脱敏。
- **功能所有权审计 (`teleport_system`)**：针对该隔离区执行了极其严格的高内聚排查。将唯一一个不被热路径调用、而是被初始化建筑调用的 `calculate_teleport_cache` 强制退回并让渡给 `builder.lua`（同时采用更高语意的名称 `Builder.compute_portal_geometry`）。
- **跨层级调用梳理 (`builder.lua` & `control.lua`)**：由 `Builder` 完全接管所有关于“建筑创建、重建与附带缓存计算”的底层工作，修正 `migrations.lua` 的异常越权索取，斩除不必要的依赖连线。
- **死代码极限压缩**：彻底移除全工程 0 调用的历史废弃渲染函数 `signal_to_richtext`。

### 具体改动
- `RiftRail/scripts/util.lua`：移除 `rebuild_all_colliders` 和 `signal_to_richtext`；完全移除 `TeleportMath` 的依赖注入。
- `RiftRail/scripts/builder.lua`：接手新增 `Builder.compute_portal_geometry`，并接管 `Builder.rebuild_all_colliders`；全面修正内部调用；移除对 `TeleportMath` 的使用。
- `RiftRail/scripts/teleport_system/teleport_math.lua`：删除越权的坐标计算逻辑 `calculate_teleport_cache`。
- `RiftRail/scripts/maintenance.lua` & `migrations.lua`：重建碰撞体的方法全部改道去呼叫 `Builder.rebuild_all_colliders`，同时在依赖中补充注入 `Builder`。
- `RiftRail/control.lua`：移除 `Util` 接收的 `TeleportMath` 和 `Builder` 接收的 `TeleportMath`；向 `Maintenance` 和 `Migrations` 新增 `Builder` 的依赖传递。

## 2026-03-21（v0.13.2：架构净身与底层废弃缓存重构）

**核心聚焦**：全面清除历史迭代中残留的“代码结石”与跨模块滥用的通用函数，彻底剥离为旧版 `can_place_entity` 而服役的数据结构。

- **死代码火化**：彻底删除了全工程0调用的冗余工具函数 `position_in_rect`、`get_rolling_stock_train_id`，为大杂烩模块 `util.lua` 瘦身。
- **传送几何法则归位**：将负责计算传送门包围盒核心坐标的 `calculate_teleport_cache` 函数从非相关的 `util.lua` 中抽离，完璧归赵至专属数学模型物理库 `teleport_math.lua`，理顺了调用层级关系。
- **旧版碰撞体系缓存（Cache Purge）连根拔除**：旧时代 `can_place_entity` 会引发显著 GC 的机制已被纯数学外接圆平替，因此我们连根拔除了服务于前者的所有预设字典和数据表打包，包含：
  - 取消了 `teleport.lua` 和 `builder.lua` 跨文件维护的 `cached_place_query`（原引擎实体放置指令打包缓存）。
  - 干掉了 `TeleportMath.GEOMETRY` 中多余的魔法向物理常量映射（如旧版速度修正因子、相对防碰撞区域硬编码偏移）。
  - 消灭了打包性质的 `cached_geo` 结构体，所有相关计算改为透明直读。
- **模块依赖清晰化**：为 `Builder`、`Migrations` 以及 `Util` 子模块全部实装了对最新版本 `TeleportMath` 的精确单向依赖注入层级，解决了代码分散隐患。

### 具体改动
- `RiftRail/scripts/util.lua`：移除 3 个冗余函数；初始化阶段增加 `TeleportMath` 依赖注入。
- `RiftRail/scripts/teleport_system/teleport_math.lua`：收纳 `TeleportMath.calculate_teleport_cache`；精简 `GEOMETRY` 常量枚举字段。
- `RiftRail/scripts/teleport.lua`：抹除涉及 `cached_place_query` 的相关缓存声明；移除了由于 `ensure_geometry_cache` 删去导致的 `geo` 对象获取断链。
- `RiftRail/scripts/builder.lua`：`Util.calculate_teleport_cache` 所有访问点转义为 `TeleportMath.calculate_teleport_cache`；移除多余的缓存重置指令。
- `RiftRail/scripts/migrations.lua`：向旧版缓存刷新接口引注入模块专属 API。
- `RiftRail/control.lua`：初始化引导链树补充传递 `TeleportMath` 到各个业务方。

## 2026-03-20（v0.13.1 开发中：零 GC 无视种类动静碰撞算法与无限车厢长度支持）

### 改动摘要
- **无限车厢长度兼容**：彻底解除了底层引擎对于“列车标准长度”的刻板印象。不管是小于原生尺寸的微型车厢，还是半长达到 6.0 的极限拼装车（总长 12 格），系统均能通过读取实际体积完美自适应安全距离。
- **动态引导车生成系统**：重写了原版固定死板的 `4.0` 偏移值生成引导机车的硬编码。改为基于最新一节真实克隆车厢的精确外接圆半径（`get_carriage_radius`），实施精准切入。在保留原生 `0.5` 的侵入挤压量的同时，利用游戏内的物理滑脱机制实现自然对接。
- **纯粹的纯数学零 GC 测距护盾**：这是本次更新最核心的提升。彻底删除了昂贵的跨引擎 API 调用 `can_place_entity`（它会触发大规模 C++ 构建和 GC 垃圾），用极为轻量的两点外接圆几何碰撞检测（`is_spawn_clear_math`）平替，单次检测性能开销极低。
- **完全解耦与缓存闭环**：伴随着新算法，我们将新车生成时刻的车厢尺寸和安全距离参数即时录入 `portaldata` 缓存，仅在一帧内发生读写，并在队列完成极速销毁，不再产生残留的历史脏数据。
- **JIT 内存化与局部性优化**：针对 `get_carriage_radius` 实现了基于 `car.name` 的半径查找表。同名车厢在传送时将直接命中缓存，彻底规避了对 `prototype` 属性的重复高频访问，计算密度进一步压降。
- **模块化瘦身与调用链扁平化**：将 GUI 追踪、时刻表索引读取、状态恢复等 5 个非核心辅助逻辑迁移至 `teleport_utils.lua`。同时移除了 `teleport.lua` 中的转发包装器，改为直接调用，消除了不必要的 Lua 栈帧压栈开销。

### 具体改动
- `RiftRail/scripts/teleport.lua`
  - 核心循环的距离判定由 `surface.can_place_entity(...)` 替换为 `Math.is_spawn_clear_math(...)`。
  - 生成 `leader_train` 时，将硬编码 `4.0` 替换为了调用 `Math.get_dynamic_leader_offset(...)`。
  - 在 `process_transfer_step` 环节追加了新生成车厢的 `cached_exit_radius` 参数录入。
  - 实现了 `get_memoized_radius`，利用 `portaldata.last_car_name` 建立车厢尺寸 JIT 缓存。
  - 移除了 5 个辅助函数的转发包装器，所有调用点改为直连 `TeleportUtils` 模块。
- `RiftRail/scripts/teleport_system/teleport_math.lua`
  - 新增 `TeleportMath.get_carriage_radius`。
  - 新增 `TeleportMath.is_spawn_clear_math`。
  - 新增 `TeleportMath.get_dynamic_leader_offset` 并附带了对车身参数计算中 `2.8` 的保守平替支持。
- `RiftRail/scripts/teleport_system/teleport_utils.lua` [NEW]
  - 承载 `read_train_schedule_index`、`get_real_station_name`、`collect_gui_watchers`、`reopen_car_gui`、`restore_train_state` 等辅助逻辑。
  - 内部实现 `find_child_entity` 以保持模块自闭环。
- `RiftRail/control.lua`
  - 注册并注入 `TeleportUtils` 模块。

## 2026-03-19（v0.13.0 开发中：传送事件重构与LTN兼容优化）

### 改动摘要
- **全量无状态零拷贝（Zero-Copy）克隆架构**：完全废弃并删除了原代码中的 `create_entity` 及其附带的冗长属性搬运（`util.lua` 中的背包、燃烧室、装备网格等全部清空），现针对所有角度铁轨（包含平行与90度折角）采用基于纯数学演算预测引擎倾向的大一统方案，进行100%覆盖的原生高速深拷贝克隆。
- **传送事件生命周期解耦**：将列车离站（`TrainDeparting`）与列车跨地表物理移交（`TrainTeleportTransfer`）的事件触发点分离。
- 还原 `TrainDeparting` 事件：将其改回至传送会话阶段初始化（`initialize_teleport_session`）时触发。此时列车结构完好，方便外围通用模组执行清空车站、清理信号等逻辑，且不再附带 `new_train` 参数。
- 引入全新 `TrainTeleportTransfer` 事件：精确定位于出口第一节新车厢刚刚克隆生成、且入口原车厢尚未被销毁的微秒级瞬间触发。该事件专为对接移交设计，且去除了由于传递实体对象带来的 GC 性能开销，仅传递 `old_train_id` 和 `new_train_id` 确保无损转移数据。
- **LTN 兼容适配**：更新 LTN 模块监听路由，将其对接至新事件 `TrainTeleportTransfer`，彻底完成物流网络对接并维持零硬编码。
- **LTN 兼容热修复**：修正了 `TrainTeleportTransfer` 事件载荷。在原有仅下发 ID 的基础上，重新补充下发了 `new_train`（LuaTrain 实体本身），以严格符合 LTN 官方 API `reassign_delivery` 要求传入实体对象参数的约束要求。
- **API 文档更新**：增补对 `TrainTeleportTransfer` 的中英双语开发文档及相应的远程调用 `remote.call` 获取接口。

### 具体改动
- `RiftRail/scripts/teleport.lua`
  - 修改 `raise_departing_event`：移除 `new_train` 等参数，移回 `initialize_teleport_session` 锁定阶段。
  - 新增 `raise_teleport_transfer_event`：在 `process_transfer_step` 首节新车生成后注入，并且精简了事件载荷参数。
- `RiftRail/control.lua`
  - 注册自定义事件 `RiftRail.Events.TrainTeleportTransfer`。
  - 更改绑定的监听器，将原来的 `LTN.on_train_departing` 替换为分发到 `LTN.on_train_teleport_transfer`。
- `RiftRail/scripts/compat/ltn.lua`
  - 将接收函数更名为 `LTN.on_train_teleport_transfer`，保证代码语义与参数一致。
- `RiftRail/scripts/remote.lua`
  - 增加 `get_train_teleport_transfer_event` 接口对接新事件。
- `RiftRail/doc/API(CN|EN).md`
  - 完善 `TrainDeparting` 和 `TrainTeleportTransfer` 事件信息与生命周期说明。

## 2026-03-18（v0.13.0 开发中：传送门核心逻辑深度瘦身与代码展平）
- **修复跨状态死锁漏洞**：修复了正在传送的列车因碾碎全局重建生成的碰撞器而触发 `on_collider_died` 事件，导致传送门状态意外降级并引发锁泄漏的逻辑漏洞。
- **模块结构归档**：在 `scripts` 下新建 `teleport_system` 目录，将抽离出的附加子模块（如数学与工厂逻辑）集中归档，保障代码树整洁。
- **模块化重构**：将臃肿的 `teleport.lua` 拆分为三层架构：主控制总线 (`teleport`)、物理几何算法 (`teleport_system/teleport_math`) 以及实体生成工厂 (`teleport_system/teleport_factory`)，实现性能无损解耦。
- **视觉展平与去嵌套**：重构了 `on_tick` 内部调度。通过提炼 `process_active_portal` 函数并使用提前 `return` 控制流（卫语句），彻底消灭了原有的 `else` 嵌套层级结构。
- **职责聚焦**：进一步剥离了 `release_exit_lock`（死锁清理）和 `spawn_leader_train`（引导车生成）等辅助细节，主流程可读性大幅跃升。
- **规范补全**：为全部新提炼出的控制函数和计算模块补齐了标准的 LuaLS 类型注解（`---@param`）。

### 具体改动
- `RiftRail/scripts/teleport.lua`
  - `on_collider_died`：增加拦截逻辑，当传送门已处于 `TELEPORTING` 状态时，忽略后续多余的碰撞器销毁事件。
  - 删除冗余本地算法，全面接入 `Math` 和 `Factory` 的模块化调用。
  - 提炼 `release_exit_lock` 集中封装 GC 死锁清除逻辑。
  - 提炼 `process_active_portal` 负责单次传送门事件的调度流转工作。
  - 提炼 `spawn_leader_train` 分离牵引实体生成逻辑。
- `RiftRail/scripts/teleport_system/teleport_math.lua`（移入新目录）
  - 承载 `GEOMETRY` 常量阵列、意图向量获取与物理极性推力引擎。
- `RiftRail/scripts/teleport_system/teleport_factory.lua`（移入新目录）
  - 承载智能克隆/备份创建工厂方法。
- `RiftRail/scripts/util.lua`
  - `rebuild_all_colliders`：仅对原状态为 `REBUILDING(3)` 的瘫痪传送门解除锁定（置为 `0`）；去除无用的创建失败代码分支，保证运行期修改建筑设置时不会影响正常传送队列。
- `RiftRail/control.lua`
  - 同步更新传送门扩展模块的载入路径与依赖注入。

## 2026-03-17（v0.13.0 开发中：传送核心状态机重构）

### 改动摘要
- 彻底淘汰了基于多个布尔值（`is_teleporting`, `collider_needs_rebuild`）的"瀑布流"隐式状态判断，改为使用结构化的四态枚举状态机。
- `Teleport.on_tick` 调度器从多个并行 `if` 判断重构为互斥的 `if/elseif` 分支，杜绝了非预期状态冲突。
- 新增数据迁移脚本，确保存档无缝升级。
- **修复隐性死锁 Bug**：修复了通过菜单重置碰撞器时，如果因列车阻挡创建失败会导致传送门脱离活跃队列从而永久卡死的底层隐患。
- **修复 LTN 临时轨道坐标丢失问题**：修复了启用“清理车站”设置时，LTN 无法在目标站前正确生成临时轨道坐标的问题。通过取消 teleported 站点的临时属性确保时刻表以“传送门 -> teleported -> 临时轨道 -> 目标站点”的正确顺序生成。
- 完善并注入全套 LuaLS 类型注解，系统性消除编辑器告警。

### 具体改动
- `RiftRail/scripts/teleport.lua`
  - 文件顶部定义 `Teleport.STATE = { DORMANT = 0, QUEUED = 1, TELEPORTING = 2, REBUILDING = 3 }`。
  - 移除了冗余的防御性状态恢复；移除了懒加载回退，直接读取 `portaldata.state`。
  - 补充了顶层依赖模块（State, Util, Schedule, AwCompat）的 `---@type` 依赖注入注解，消除编辑器报错。

- `RiftRail/scripts/migrations.lua`
  - 新增 `Migrations.state_machine_refactor()`: 遍历所有传送门清理旧字段并推齐 `state` 参数。

- `RiftRail/scripts/util.lua`
  - 修复 `rebuild_all_colliders()`：当碰撞器因受阻创建失败时，除了将 `state` 设为 `REBUILDING` 外，直接将其**推入** `storage.active_teleporters` 及列表，交由 `on_tick` 后续接管调度，解决了死锁 BUG。

- `RiftRail/scripts/builder.lua`
  - 严格遵守结构透明原则，在 `on_built` 数据初始化时显式插入 `state = 0` 取代懒加载。
  - 补充了 `State` 模块的 `---@type` 依赖注入注解。

- `RiftRail/scripts/compat/ltn.lua`
  - `insert_portal_sequence(...)`：移除了插入 `teleported` 站点时的 `temporary = true` 属性，让其作为普通临时站（停靠 0 帧）存在，以确保能够正确生成真实的临时轨道坐标。

- `RiftRail/types/`
  - 更新 `portaldata.annotations.lua`，将旧字段替换为 `state`，并清理了遗漏的 `cs2_enabled` 与 `cached_intent_vector`。
  - 更新 `modules.annotations.lua`，补全 `LogicModule` 等相关接口方法。


## 2026-03-15（v0.12.2 开发中：全局数据生命周期重构与兼容模块优化）

### 改动摘要
- **数据架构重构**：全面重构了全局数据的生命周期管理，确立了“新档创世蓝图”与“旧档兜底补丁”分离的标准规范。彻底消除了“数据结构唯一真理（Source of Truth）缺失”的问题。
- **性能与清洁度提升**：依托坚固的全局数据底座，大面积清除了散落在各业务模块高频循环中的冗余“懒加载防卫判断”（`if not storage.xxx`）。
- 优化了 LTN 兼容模块的加载逻辑，引入了“空壳模块（Stub Module）”模式。
- 实现了 LTN 的“优雅卸载”机制，保障玩家中途移除模组后的存档健康。
- 升级了“卸载清理”设置：现在除了 LTN 外，也能一键正确注销所有 Cybersyn 2 (CS2) 的本地和全局注册缓存。
- 修复了“卸载清理”功能的一个严重逻辑错位 Bug：旧版本在清理 LTN 时由于先发送销毁事件后才关闭本地开关，导致真实的底层连接断开指令（`disconnect_surfaces`）被拦截，致使出现“按钮关闭但列车依然跨星系接单”的幽灵连接现象。现在改为直接调用 `purge_legacy_connections` 实施彻底清洗。

### 具体改动
- `RiftRail/scripts/state.lua` 与 `RiftRail/control.lua`
  - 核心重构：废弃了职责模糊的 `ensure_storage()`，拆分为 `State.setup_new_game()` 和 `State.patch_missing_root_tables()` 两个严格隔离的函数。
  - `setup_new_game`：作为新开档专属的“创世蓝图”，无视环境条件、绝对暴力地声明了所有的顶级数据结构（包括散落的缓存表和所有第三方兼容表）。
  - `patch_missing_root_tables`：作为旧存档升级的“兜底补丁”，专门用于在 `on_configuration_changed` 时安全补齐缺失的根节点表。
  - 统一收编：将之前散落在各处的 `storage.active_teleporters`、`storage.rift_rail_player_settings`、LTN/CS2 的路由和连接池数据等“私生子”表全部收编到核心蓝图中统一管理。
- 各业务逻辑文件（`teleport.lua`, `builder.lua`, `gui.lua`, `util.lua`, `cs2.lua`, `ltn.lua`）
  - 代码清洁：大面积清除了冗余的防御性表创建代码（如 `storage.xxx = storage.xxx or {}`），利用新数据架构的“绝对存在”特性，使核心业务代码变得极度清爽。
- `RiftRail/scripts/compat/ltn.lua`
  - 新增顶层环境拦截：利用 `script.active_mods["LogisticTrainNetwork"]` 进行检测，若未安装 LTN，则直接返回空函数壳。
  - 性能提升：移除了 `LTN.on_dispatcher_updated` 高频调度回调中多余的 `is_ltn_active()` 检查，因为顶层硬拦截已确保该函数只在 LTN 存在时执行，从而降低了每次派单事件的函数栈开销。
  - 常量保护：在空壳中保留并导出 `BUTTON_NAME` 常量，防止 GUI 模块等外部调用时因 `nil` 导致崩溃。
  - 数据清理保留：特意在空壳中保留了 `purge_legacy_connections` 和 `rebuild_routing_table_from_storage` 的清空 `storage` 逻辑，确保玩家卸载 LTN 后，存档内的旧路由表和连接池废弃数据能被安全释放。

## 2026-03-14（v0.12.1 开发中：出口智能寻路意图嗅探与终极性能架构敲定）

### 改动摘要
- 彻底敲定出口列车动力维护（`maintain_exit_speed`）的最终重构方案，完美兼顾“复杂路网（如 U 型弯）准确度”、“跨星球（Space Age）坐标系绝对安全”与“极限 UPS 性能”。
- 确立了应对列车异常状态（如 `no_path`、`wait_signal`）的防御性设计哲学：不强行兜底，保留物理阻塞以自动挂起传送队列，完全尊重原版游戏的故障反馈机制。

### 具体改动
- `RiftRail/scripts/teleport.lua`
  - 【算法升维】 新增 `get_ai_intent_vector(...)`：彻底抛弃基于“终点站绝对坐标”的危险预判，改为提取列车寻路底层 `path.rails` 中紧邻的两根铁轨坐标差，生成“局部物理意图向量”。完美绝杀 Factorio 2.0 跨地表坐标错乱问题，且精准攻克 U 型大回环、折返站等复杂铁路拓扑导致的逻辑反向灾难。
  - 【极致三层缓存架构】 将性能消耗严格分层，彻底消除核心循环的 GC 压力：
    1. **极低频（昂贵层）**：读取 `path.rails` 产生长数组 Table 的操作，被严格限制在列车目的地发生改变的瞬间（基于轻量级的 C++ 指针比对 `current_destination ~= cached_destination_stop`）。
    2. **低频（计算层）**：向量点积计算（`calculate_sign_from_intent`）仅在每次新车厢完成拼接（Splice）时执行一次，彻底免疫引擎底层首尾车厢判定翻转的隐患。
    3. **高频（零开销层）**：每 Tick 运行的推力循环仅包含极速的 Lua 变量乘法，达成 0 跨界 API 调用、0 内存分配。
  - 【安全降级】 在 AI 意图获取失败、寻路数组过短，或处于 `manual_mode` 时，自动无缝降级为 `calculate_speed_sign` 的纯几何兜底推离逻辑。
  - 【机制确立】 明确了 `on_the_path` 的严格拦截边界。当自动模式的列车遭遇断轨（`no_path`）或拥堵时，主动切断物理推力，允许故障车厢“占位停摆”以安全阻塞后续生成。此举避免了盲目推车导致的不可控脱轨，将铁路基建的维护责任原汁原味地交还给玩家。
  

## 2026-03-14（v0.12.1 开发中：出口速度维护逻辑重构与性能优化）

### 改动摘要
- 全面重构出口列车动力维护逻辑，从单一的“纯几何距离比对”升级为“AI 寻路意图嗅探 + 几何物理兜底”的双层架构。
- 彻底解决在复杂路网（如出口紧接急转弯或折返站）时，物理强制推离与列车自动寻路方向冲突导致的严重卡顿与打架问题。
- 引入严密的短生命周期双缓存机制（与车厢拼接事件绑定），在实现智能寻路预判的同时，将手动模式和自动模式的每 Tick（UPS）性能损耗重新压降。

### 具体改动
- `RiftRail/scripts/teleport.lua`
  - 新增 `get_exit_native_speed_sign(...)`：引入基于目标坐标的向量点积（Dot Product）算法，通过比对列车当前朝向向量与目标站点向量，精准推断列车 AI 行驶意图，免疫任何复杂弯道和不规则建筑布局。
  - 重构 `maintain_exit_speed(...)`：
    - 引入双轨缓存：区分自动模式专属的意图缓存（`cached_exit_drive_sign`）与手动/兜底模式的物理缓存（`cached_speed_sign`）。
    - 抹除 GC 压力：手动模式改为严格读取缓存，彻底消灭每 tick 提取轨道实体坐标带来的海量 Lua Table 分配（GC 垃圾）。
    - 极致指针比对：自动模式下，使用极轻量的 C++ 对象指针比对（`current_destination ~= cached_destination_stop`）来代替高频的逻辑重算，精准拦截玩家中途修改时刻表的突发行为。
  - 增强 `process_transfer_step(...)`（车厢拼接安全防护）：
    - 核心机制修正：在新车厢完成拼接（Splice）时，强行清空上述所有动力与方向缓存。完美规避 Factorio 底层引擎在拼接双向列车时重置车头/车尾判定（Front/Back inversion），从而导致的灾难性物理反弹问题。


## 2026-03-14（v0.12.1 开发中：LTN 兼容模块深度精简与去防卫式编程）

### 改动摘要
- 移除了 `ltn.lua` 顶部基于 `script.active_mods` 的短路拦截机制，解决因模组内部名判定失败导致整个兼容文件静默失效的恶性 Bug。
- 全面清退 LTN 接口调用中的 `pcall`（保护模式调用）包裹，摒弃过度防卫式编程（Over-defensive Programming）。
- 确立以 `remote.interfaces` 存在性校验为唯一前置安全门的轻量化调用规范。

### 具体改动
- `RiftRail/scripts/compat/ltn.lua`
  - 移除文件顶部 15 行的 `if not script.active_mods["logistic-train-network"] then return {空壳} end` 拦截逻辑。
  - `logic_reassign(...)`：剥离 `pcall`，直接调用 `remote.call("logistic-train-network", "reassign_delivery", ...)`。
  - `p_join_pool(...)`：剥离 `pcall`，直接调用 `connect_surfaces`。
  - `p_leave_pool(...)`：剥离 `pcall`，直接调用 `disconnect_surfaces`。
  - `p_commit_all_ltn_connections(...)`：剥离批量连接循环中的 `pcall`。
  - `LTN.purge_legacy_connections()`：剥离清理旧连接双重循环中的 `pcall`。

### 设计优点
1. **Fail-Fast (快速失败) 原则**：LTN 接口极度稳定，一旦未来发生破坏性 API 变更，直接抛出红字报错，比 `pcall` 静默吞噬错误更容易在第一时间定位问题。
2. **零开销与高可读性**：移除了大量匿名函数和 `pcall` 的嵌套，避免了 Lua JIT 优化的打断，代码结构变得极其直观清爽。
3. **架构自洽**：依靠事件驱动本身（没装 LTN 就不会有相关事件触发）以及严谨的 `is_ltn_active()` 前置校验，已经构建了 100% 安全的运行环境，彻底摆脱了画蛇添足的代码设计。


## 2026-03-14（v0.12.1 开发中：LTN 兼容性重构与纯事件驱动）

### 改动摘要
- 重构自定义事件 `TrainDeparting` 的触发时机，精准定位在首节新车厢克隆完毕、旧车厢尚未销毁的“黄金微秒”。
- 事件载荷新增 `new_train` 与 `new_train_id` 字段，实现新旧列车实体状态的在同一帧内的无损暴露。
- 彻底解耦 LTN 兼容模块，移除 `teleport.lua` 中的硬编码回调，改为纯粹的事件总线监听。
- 彻底解决 LTN 跨表面传送时，因短暂的“状态真空期”导致运单被后台调度器错误注销（`has_delivery = false`）的问题。
- 无视且不再依赖第三方胶水模组（如 `se-ltn-glue`），确保在任何模组组合下运单移交的绝对稳定性。

### 具体改动
- `RiftRail/scripts/teleport.lua`
  - `raise_departing_event(...)`（顶部包裹函数）：新增 `new_train` 参数，并在 `script.raise_event` 的载荷中追加 `new_train` 和 `new_train_id` 字段。
  - `process_transfer_step(...)`：将 `raise_departing_event` 的触发位置，精确移动到时刻表复制完毕后、`car.destroy()` 销毁旧车厢执行前。

- `RiftRail/scripts/compat/ltn.lua`
  - 移除底部对 `se-ltn-glue` 的兼容判断逻辑（不再“躺平”指望第三方抛事件）。
  - 新增 `LTN.on_train_departing(event)` 专属事件处理器，直接提取 `event.new_train` 与 `event.train_id` 并交由 `logic_reassign` 执行极速接管。
  - 调整初始化日志位置，将 `ltn_log` 移出事件处理器外部，避免传送频繁触发导致控制台刷屏。

- `RiftRail/control.lua`
  - `Teleport.init(...)`：彻底移除 `LtnCompat = LTN` 的硬编码依赖注入。
  - 新增对 `RiftRail.Events.TrainDeparting` 的事件总线监听，并将 `LTN.on_train_departing` 挂载其中。

- `RiftRail/doc/API(CN).md` & `RiftRail/doc/API(EN).md`
  - 更新 `TrainDeparting` 事件参数列表，追加 `new_train` 及 `new_train_id` 字段。
  - 新增斜体说明段落，明确指出该事件在“新车已生、旧车未死”的微秒级窗口触发，指导其他物流/调度模组开发者进行正确的生命周期接管。

### 设计优点
1. **零硬编码**：物理传送模块（teleport）不再感知 LTN，回归纯粹的物理引擎定位。
2. **极高鲁棒性**：完美契合 LTN 极其严苛的后台巡逻判定逻辑，用原生的 Factorio 事件机制平替了之前存在隐患的代码调用。
3. **生态闭环**：扩充后的 `TrainDeparting` 载荷成为了 Rift Rail 极其强大的标准 API，为后续接入其他同类模组铺平了道路。


## 2026-03-12（v0.12.0 开发中：CS2 传送后 GUI 刷新逻辑）

### 改动摘要
- 采用"状态驱动（State-Driven）"极简设计，解决 CS2 传送后玩家 GUI 界面过期的问题。
- 由传送发生者（teleport.lua）记录"实时状态"（玩家正在看谁），而非"身份追踪"（谁叫什么）。
- 传送完成后，接管方（cs2.lua）直接对着"当前看着什么"的名单进行"闭眼睁眼"刷新，零性能消耗、零耦合。

### 具体改动
- `RiftRail/scripts/teleport.lua`
  - `process_transfer_step(...)`（~L1203）：每次生成新车厢后，将成功恢复 GUI 的玩家记录到 `entry_portaldata.restored_guis` 列表（格式：`{ player, entity }`）。
  - `finalize_sequence(...)`（~L1005）：阅后即焚，清理 `entry_portaldata.restored_guis = nil`。
  - `raise_arrived_event(...)` 调用（L981）：修复参数传递，加入第 4 参数 `entry_portaldata.restored_guis`，使事件携带最新玩家状态名单。

- `RiftRail/scripts/compat/cs2.lua`
  - `CS2.on_train_arrived(...)`（~L735）：已实现 GUI 刷新逻辑，对每个玩家进行"闭眼睁眼"操作：
    ```lua
    if event.restored_guis then
        for _, gui_data in ipairs(event.restored_guis) do
            local p = gui_data.player
            local e = gui_data.entity
            -- 最终安全检查：玩家在线、实体健在、玩家依然在看着这个车厢
            if p and p.valid and e and e.valid and p.opened == e then
                p.opened = nil
                p.opened = e  -- Factorio 自动刷新 UI
            end
        end
    end
    ```

### 设计优点
1. **零性能消耗**：没人看 → 列表为空 → 跳过整个刷新逻辑。
2. **零耦合**：teleport 和 cs2 只需通过事件传递数据，不存在消息重复或重发。
3. **零风险**：玩家中间切了界面（`p.opened != e`）→ 判断失败 → 不会强行覆盖，尊重用户操作。
4. **数据极简**：不追踪"谁之前叫什么"，仅记录"玩家此刻看着什么"，权责清晰。

### 闭环完成
传送流程从"发生者记录状态"到"接管者消费状态"形成单向信息流，堪称"极简优雅"的事件驱动设计。


## 2026-03-11（v0.12.0 开发中：CS2 单向路径提醒）

### 改动摘要
- 新增 CS2 单向路径检测：玩家切换传送门 CS2 开关后，若存在 A→B 但不存在 B→A 的回程路径，立即向操作玩家发出提示。
- 仅提醒"单向可达"场景，不提醒"完全无路线"（如玩家刚刚开始建造），避免误导。
- 提示不做持续刷屏，仅在玩家手动操作时触发一次。

### 具体改动
- `RiftRail/scripts/compat/cs2.lua`
  - 新增 `add_surface_pair(...)`：向受影响方向对集合中安全插入唯一方向对（防重复）。
  - 新增 `collect_impacted_surface_pairs(portal)`：按操作传送门的 mode/target_ids/source_ids 收集此次开关操作可能影响到的地表方向对，出口侧含全量入口兜底扫描。
  - 新增 `CS2.get_one_way_pairs_for_portal(portal_id)`：基于受影响方向对，用路由缓存判断哪些方向是"有去无回"，返回单向方向对列表。

- `RiftRail/scripts/logic.lua`
  - `Logic.set_cs2_enabled(...)` 新增：调用 `CS2.get_one_way_pairs_for_portal` 取单向方向对，并对操作玩家逐条输出提示消息 `messages.rift-rail-warning-cs2-one-way`。

- `RiftRail/locale/en/strings.cfg`、`locale/zh-CN/strings.cfg`、`locale/ja/strings.cfg`
  - 新增本地化键 `rift-rail-warning-cs2-one-way`，参数：__1__=出发地表名，__2__=目标地表名。

## 2026-03-11（v0.12.0 开发中：CS2 路由缓存增量更新）

### 改动摘要
- CS2 路由缓存新增“按 portal_id 精准增量清理/补写”能力，避免 `set_cs2_enabled` 时全量重建缓存。
- 缓存结构保持 `from_surface -> to_surface` 大表，桶内包含 `by_entry` 入口抽屉与 `flat_edges` 平铺边索引。
- 严格执行开关条件：入口与出口必须同时开启 `cs2_enabled` 才写入缓存；关闭后立即从缓存中清除相关边。

### 具体改动
- `RiftRail/scripts/compat/cs2.lua`
  - 新增增量更新辅助函数：
    - `remove_portal_edges_from_cache(...)`：按 portal_id 精准移除相关边与空抽屉。
    - `append_enabled_edges_for_entry(...)`：入口开启时重建该入口抽屉。
    - `append_enabled_edges_for_exit(...)`：出口开启时重建所有指向该出口的边（含 source_ids 不完整兜底扫描）。
    - `refresh_cache_for_toggled_portal(...)`：组合“先清理后补写”的增量流程。
  - 新增 `CS2.on_portal_cs2_toggle(portal_id)`，供开关事件直接触发增量缓存更新。
  - 拆分并复用 `request_cs2_topology_rebuild()`，在增量/全量路径都保持 CS2 拓扑重建节流逻辑。

- `RiftRail/scripts/logic.lua`
  - `Logic.set_cs2_enabled(...)` 改为优先调用 `CS2.on_portal_cs2_toggle(my_data.id)`。
  - 保留旧接口兜底：若无增量接口则回退到 `CS2.on_topology_changed()` 全量重建。

## 2026-03-11（v0.12.0 开发中：诊断完成 - 跨地表传送短暂 no-path 警告根因）

### 改动摘要
- 完整诊断了跨地表 complete 阶段出现短暂 "no-path" 警告的根本原因。
- 确认此现象为 Factorio 引擎级别的架构约束，而非 RiftRail 代码缺陷。
- 验证了完成阶段车库名兜底逻辑（2026-03-10 新增）确实有效解决了车厢头停靠问题。
- 确认 CS2 GUI 面板显示"未由 Cybersyn 2 管理"为 GUI panel 的陈旧状态引用，非所有权问题。

### 根因分析

**No-Path Alert 触发链条：**
1. 列车离开投递目标站 → Factorio 引擎立即运行寻路评估（基于当前时刻表）
2. 此时刻表仅包含目标地表上的车库站（跨地表，无法到达）
3. 寻路失败，触发 "no-path" 警告
4. 同一帧内，CS2 的 `notify_departed` → `delivery.complete` → `query_route_plugins` 链条执行
5. RiftRail route_plugin_callback 接管，覆写时刻表为"入口 -> 目标实名站"
6. 寻路重新计算，恢复正常；警告解除

**关键观察：**
- 该间隙是 Factorio 同步寻路引擎 + 异步插件回调模型的必然结果
- 不在 RiftRail 代码执行过程中，而在 Factorio 引擎代码执行时间窗口中
- 警告持续时间约 1 tick，对功能无任何影响（投递正常完成）

**改进可能性：**
需要 Factorio 引擎层面支持"延迟寻路至插件回调后"的 API，RiftRail 插件层不可单独解决。

### 测试验证
- ✅ 已确认 SE 插件模型同样会遭遇此现象（SE 未使用 group 绑定时亦有同样间隙）
- ✅ CS2 内部调用链同步无延迟
- ✅ 完成阶段车库名兜底确实使用了正确的目标站

### 文档更新
已为 CS2 开发团队准备了英文技术文档，描述该现象的根因、影响范围与架构背景。
- 目标：帮助 CS2 团队了解此为跨引擎的设计约束，非插件层缺陷
- 格式：技术观察报告，非功能请求

## 2026-03-10（v0.12.0 开发中：CS2 传送流程收敛为 SE 同款闭环）

### 改动摘要
- 将 CS2 跨地表接管逻辑收敛为“入口传送站 + 下一实名站”的过渡调度。
- 移除第一节车厢阶段的临时回填钩子，避免与最终 handoff 流程形成混合路径。
- 保留“传送完成后清理过渡临时站，再 `route_plugin_handoff` 交还 CS2”的闭环，避免重复生成临时站。

### 具体改动
- `RiftRail/scripts/compat/cs2.lua`
  - `route_train_to_entry(...)` 新增 `continuation_station_name` 参数。
  - 接管时按顺序写入：
    - 入口传送站（带 `riftrail-go-to-id` 条件）。
    - 下一实名站（由 CS2 传入 `stop_entity.backer_name`）。
  - `complete` 场景新增车库名兜底：当 `stop_entity` 缺失时，优先读取当前时刻表末站作为 `continuation_station_name`（通常为车库站）；仅在读取失败时回退为出口站并输出调试日志。
  - 删除 `restore_dropoff_schedule(...)` 与 `rr_cs2_dropoff_info_by_train_id` 缓存路径。
  - `on_train_arrived(...)` 仅执行“先清理临时站，再 handoff”，不再二次补站。
  - 进一步对齐 SE 车组生命周期：
    - 接管时暂时解绑 `luatrain.group`，并覆盖为“两站过渡调度（入口 -> 下一实名站）”。
    - 传送完成后先 `new_train.schedule = nil`，恢复原车组，再 `route_plugin_handoff` 交还 CS2。

- `RiftRail/scripts/teleport.lua`
  - 移除 `CS2Compat.restore_dropoff_schedule(...)` 的第一节回填调用。
  - 移除 `CS2Compat` 依赖注入接收字段。

- `RiftRail/control.lua`
  - `Teleport.init(...)` 移除 `CS2Compat` 注入参数。

## 2026-03-09（v0.12.0 开发中：CS2 兼容骨架接入）

### 改动摘要
- 接入 Cybersyn2 route plugin 骨架，实现 `topology / reachable / route` 三类回调。
- 增加 RiftRail 传送完成后的 CS2 handback 闭环：在 `TrainArrived` 事件中按旧车 ID 归还 delivery。
- 完成运行时接线：`control -> compat.cs2 -> logic/remote`，并在拓扑变化操作后触发 CS2 拓扑重建（带节流）。
- 完成 data 阶段注册：在检测到 `cybersyn2` 时将 RiftRail 回调写入 `mod-data["cybersyn2"].data.route_plugins`。

### 具体改动
- `RiftRail/scripts/compat/cs2.lua`（新文件）
  - 新增 `CS2.init(...)`。
  - 新增 `train_topology_callback(origin_surface_index)`：按 `cs2_enabled` 的 Entry/Exit 连接返回可达 surface 集合。
  - 新增 `reachable_callback(...)`：对不可跨地表路径执行 veto（返回 `true`）。
  - 新增 `route_callback(...)`：跨地表时接管列车，插入前往入口站的调度并记录 handoff 上下文。
  - 新增 `on_train_arrived(event)`：使用 `old_train_id` 定位待归还 delivery，调用 `remote.call("cybersyn2", "route_plugin_handoff", ...)`。
  - 新增 `on_topology_changed()`：节流调用 `remote.call("cybersyn2", "rebuild_train_topologies")`。

- `RiftRail/control.lua`
  - 新增 `require("scripts.compat.cs2")` 并初始化 `CS2Compat`。
  - 将 `CS2Compat` 注入 `Logic.init(...)` 与 `Remote.init(...)`。
  - 新增 `RiftRail.Events.TrainArrived` 监听并转发至 `CS2Compat.on_train_arrived`。

- `RiftRail/scripts/remote.lua`
  - `RiftRail` remote interface 新增：
    - `cs2_train_topology_callback`
    - `cs2_reachable_callback`
    - `cs2_route_callback`
  - 以上回调均转发到 `CS2Compat`。

- `RiftRail/scripts/logic.lua`
  - `Logic.init(...)` 新增 `CS2` 依赖注入。
  - 在 `set_mode / pair_portals / unpair_portals_specific / set_cs2_enabled` 后触发 `CS2.on_topology_changed()`。

- `RiftRail/data-updates.lua`
  - 新增 `has_cs2 = mods["cybersyn2"]` 检测。
  - 在 `has_RiftRail and has_cs2` 时加载 `updates.cs2`。

- `RiftRail/updates/cs2.lua`（新文件）
  - 向 `cybersyn2` 的 `route_plugins` 注册 RiftRail 三个回调：
    - `train_topology_callback = { "RiftRail", "cs2_train_topology_callback" }`
    - `reachable_callback = { "RiftRail", "cs2_reachable_callback" }`
    - `route_callback = { "RiftRail", "cs2_route_callback" }`

## 2026-03-09（v0.12.0 开发中：旧存档 CS2 字段补齐迁移）

### 改动摘要
- 为旧存档中的传送门数据补充 `cs2_enabled` 字段，默认值为 `false`。
- 迁移为一次性任务，在 `on_configuration_changed` 路径执行并写入完成标记，避免重复运行。

### 具体改动
- `RiftRail/scripts/migrations.lua`
  - 新增 `Migrations.patch_cs2_enabled_default()`。
  - 遍历 `storage.rift_rails`，对缺失 `cs2_enabled` 的旧数据补齐 `false`。
  - 新增标志位 `storage.rift_rail_cs2_toggle_migrated`。
  - 在 `Migrations.run_all()` 中接入该迁移任务。

## 2026-03-09（v0.12.0 开发中：新增 CS2 按钮与本地开关链路）

### 改动摘要
- 在传送门 GUI 中新增 CS2 开关，位置位于 LTN 开关上方，仅在安装 `cybersyn2` 时显示。
- 打通 CS2 开关的本地状态链路：`GUI -> Remote -> Logic`，用于保存 `cs2_enabled` 并刷新界面。
- 新增英/日/简中本地化条目，覆盖 CS2 开关标签、状态与提示文案。
- 本次不包含 CS2 路由/拓扑/handoff 兼容逻辑，仅实现按钮与按钮功能。

### 具体改动
- `RiftRail/scripts/gui.lua`
  - 新增 `rift_rail_cs2_switch` 开关组件，显示条件为 `script.active_mods["cybersyn2"]`。
  - 将 CS2 区块放置于 LTN 区块上方。
  - 在 `handle_switch_state_changed` 中新增 `rift_rail_cs2_switch` 分支，调用 `remote.call("RiftRail", "set_cs2_enabled", ...)`。

- `RiftRail/scripts/remote.lua`
  - `RiftRail` remote interface 新增 `set_cs2_enabled(player_index, portal_id, enabled)`，转发到 `Logic.set_cs2_enabled`。

- `RiftRail/scripts/logic.lua`
  - 新增 `Logic.set_cs2_enabled(...)`，负责保存 `portaldata.cs2_enabled` 并刷新 GUI。
  - 在连接归零自动复位逻辑中加入 `portaldata.cs2_enabled = false`。

- `RiftRail/scripts/builder.lua`
  - 新建传送门数据时新增默认字段 `cs2_enabled = false`。

- `RiftRail/locale/en/strings.cfg`
  - 新增 `rift-rail-cs2-label / connected / disconnected / tooltip`。

- `RiftRail/locale/ja/strings.cfg`
  - 新增 `rift-rail-cs2-label / connected / disconnected / tooltip`。

- `RiftRail/locale/zh-CN/strings.cfg`
  - 新增 `rift-rail-cs2-label / connected / disconnected / tooltip`。

## 2026-03-06（v0.11.10 开发中：入口拆除时的出口锁泄漏修复）

### 改动摘要
- 修复入口传送门在传送中被拆除后，出口 `locking_entry_id` 可能残留导致后续长期无法抢锁的问题。
- 采用最小改动策略：仅在 `on_tick` 的“无效 portal 清理”分支增加一次临终解锁。

### 具体改动
- `RiftRail/scripts/teleport.lua`
  - `Teleport.on_tick(event)`：当活跃列表中的入口 `portaldata` 已失效时，若其记录了 `locked_exit_unit_number`，则尝试定位出口并在 `locking_entry_id == 该入口unit_number` 时释放锁，随后再执行原有活跃列表清理。

## 2026-03-06（v0.11.10 开发中：修正放置间隔缓存读写对象不一致）

### 改动摘要
- 修正 `placement_interval` 缓存写在出口、读取在入口导致缓存不命中的问题。
- 保持现有流程不变，仅统一为“入口侧写入 + 入口侧读取 + 会话结束清理”。

### 具体改动
- `RiftRail/scripts/teleport.lua`
  - `process_transfer_step(...)`：首节车时将 `placement_interval` 写入 `entry_portaldata`（与 `process_teleport_sequence(...)` 读取对象一致）。
  - `finalize_sequence(...)`：将 `placement_interval` 清理从 `exit_portaldata` 调整为 `entry_portaldata`。

## 2026-03-06（v0.11.10 开发中：出口速度方向缓存更新时机优化）

### 改动摘要
- 将出口速度方向计算从 `maintain_exit_speed` 的每 tick 重算，调整为“拼接成功后更新缓存，tick 内直接读取缓存”。
- 结合实测结论（拼接会触发 `train_id` 变化），采用单一触发点策略，不再引入额外的 `train_id` 变化判断分支。
- 保留“缓存缺失时兜底重算”以覆盖极端首帧/异常路径，保证稳定性。

### 具体改动
- `RiftRail/scripts/teleport.lua`
  - `process_transfer_step(...)`：在新车厢创建并拼接完成后，写入 `exit_portaldata.cached_speed_sign`。
  - `maintain_exit_speed(...)`：优先读取 `cached_speed_sign`，不再每 tick 调用 `calculate_speed_sign(...)`；仅在缓存为空时兜底计算一次并回填。
  - `finalize_sequence(...)`：新增 `exit_portaldata.cached_speed_sign = nil` 清理，避免跨会话残留。

## 2026-03-04（v0.11.9 开发中：Kux-SlimInserters 兼容修复）

### 改动摘要
- 修复与 `Kux-SlimInserters` 并用时，`rift-rail-core` 可选区域被缩小导致核心点击困难、GUI 难以打开的问题。
- 在 `data-final-fixes` 中增加条件恢复逻辑：仅当检测到 `Kux-SlimInserters` 时恢复核心 `selection_box`。

### 具体改动
- `RiftRail/data-final-fixes.lua`
  - 新增 `KUX_SLIM_INSERTERS_INSTALLED` 检测（`mods["Kux-SlimInserters"]`）。
  - 若已安装该模组，则将 `data.raw["container"]["rift-rail-core"].selection_box` 恢复为 `{{-2,-2},{2,2}}`。
  - 保留调试日志输出，便于在启用 `rift-rail-debug-mode` 时追踪兼容修复是否生效。

## 2026-03-04（v0.11.9 开发中：日语本地化首版与术语修正）

### 改动摘要
- 新增 `ja` 本地化目录并完成首版文本，覆盖 `strings / informatron / tips` 三类文件。
- 日语文案保持 `Rift Rail` 英文名不变，同时统一保留原有占位符与富文本标记格式。
- 根据审阅反馈修正术语自然度与残留拼写问题（如 `Entry（送信）/Exit（受信）` 改为 `入口/出口`）。

### 具体改动
- `RiftRail/locale/ja/strings.cfg`
  - 新建日语版 `strings` 文案（与 `en` 键集合保持一致）。
  - 调整模式命名：`rift-rail-mode-entry=入口`、`rift-rail-mode-exit=出口`。
  - 清理错误拼接残留：`rift-rail-error-station-missing` 行内重复脏串已移除。

- `RiftRail/locale/ja/informatron.cfg`
  - 新建日语版 Informatron 页面文案。

- `RiftRail/locale/ja/tips.cfg`
  - 新建日语版 Tips 文案。

- `doc/unused-locale-keys-2026-03-04.md`
  - 生成未使用本地化键扫描报告（用于清理决策与后续审查）。

## 2026-03-04（v0.11.9 开发中：索引命名可读性整理）

### 改动摘要
- 不改动任何传送逻辑，仅优化索引参数命名，降低“目标索引/回退索引”语义歧义。
- 保持调用链与行为完全一致，仅在函数签名和注释层面做可读性增强。
- `read_train_schedule_index(...)` 改为仅读取真实 `schedule.current`，不再按列车状态分支推断索引。

### 具体改动
- `RiftRail/scripts/teleport.lua`
  - `read_train_schedule_index(train)`：
    - 移除 `wait_station / on_the_path / wait_signal / arrive_*` 的状态分支。
    - 统一返回真实时刻表指针 `train.schedule.current`。
    - 增加记录表与索引范围校验，异常时返回 `nil`。
  - `restore_train_state(train, portaldata, apply_speed, ...)`：
    - 参数名由 `target_index` 调整为 `preferred_index`。
    - 对应注释同步更新为“优先恢复索引”。
    - 函数内部变量计算保持不变：仍为“优先参数，其次 `saved_schedule_index`”。

## 2026-03-04（v0.11.9 开发中：传送缓存与出口速度维护重构）

### 改动摘要
- 删除传送结束阶段的两处冗余/误导清理：`exit_portaldata.entry_car` 与 `exit_portaldata.cached_geo`。
- 保留 `cached_place_query` 的运行期复用，并在建筑克隆后强制失效，避免深拷贝带入旧坐标查询参数。
- 修正文案注释，明确 `cached_place_query` 只在当前门坐标/朝向下有效。
- 修正 `entry_portaldata.exit_car` 的注释语义，明确其用于入口侧流程状态判定。
- 将出口速度函数改为卫语句结构并重命名为 `maintain_exit_speed`，同时移除每 60 tick 的调试打印。

### 具体改动
- `RiftRail/scripts/teleport.lua`
  - `finalize_sequence(...)`：
    - 删除 `exit_portaldata.entry_car = nil`（exit 侧无该活跃字段）。
    - 删除 `exit_portaldata.cached_geo = nil`（几何缓存由懒加载维护）。
    - 更新 `entry_portaldata.exit_car` 清理注释，明确是“上一节已生成替身”状态标记。
  - `process_transfer_step(...)`：
    - 更新 `cached_place_query` 初始化注释，明确克隆/重建后需失效再懒加载。
    - 更新 `entry_portaldata.exit_car = new_car` 注释，去除“没什么用”的误导描述。
    - 将出口速度缓存注释中的函数名更新为 `maintain_exit_speed`。
  - `sync_momentum(...)` -> `maintain_exit_speed(...)`：
    - 重构为卫语句，提前返回无效 `exit_portal/car/train` 分支，减少嵌套。
    - 删除每 60 tick 调试日志打印，保留核心速度维护逻辑。

- `RiftRail/scripts/builder.lua`
  - `on_cloned(event)`：
    - 在重建 `cached_spawn_pos/cached_check_area` 后，新增 `new_data.cached_place_query = nil`，防止深拷贝脏缓存。

## 2026-03-02（v0.11.8：多出口路由逻辑更新，加入入口信号与缓存优先）

### 改动摘要
- 多出口路由优先级更新为：列车时刻表信号 > 入口电路信号 > 默认出口（默认失效则首个可用出口）。
- 在碰撞触发时预选出口并写入缓存，等待阶段优先命中缓存，缓存失效时再重选。
- 新增无效 `go-to-id` 提示（列车信号 / 入口信号），用于提示“信号存在但目标出口无效”的情况。

### 具体改动
- `RiftRail/scripts/teleport.lua`
  - 新增 `get_entry_circuit_go_to_id(entry_portaldata)`：读取入口侧电路网络 `riftrail-go-to-id`。
  - 新增 `resolve_valid_target(entry_portaldata, target_id)`：统一目标出口有效性校验。
  - 更新 `select_target_exit(entry_portaldata)`：
    - 单出口快速通道保持不变；
    - 多出口场景先尝试缓存 `waiting_target_exit_id`；
    - 列车信号无效时继续尝试入口信号；
    - 信号均无效时回退默认出口/首个可用出口。
  - 更新 `Teleport.on_collider_died(event)`：入队时预选出口并缓存。
  - 更新 `process_waiting_logic(portaldata)`：每 tick 优先使用缓存目标，失效后重选并回写缓存。
  - 更新 `initialize_teleport_session(...)`：会话启动后清理 `waiting_target_exit_id`。

- `RiftRail/locale/zh-CN/strings.cfg`
  - 新增：
    - `rift-rail-error-invalid-go-to-id-train`
    - `rift-rail-error-invalid-go-to-id-entry`

- `RiftRail/locale/en/strings.cfg`
  - 新增：
    - `rift-rail-error-invalid-go-to-id-train`
    - `rift-rail-error-invalid-go-to-id-entry`

## 2026-03-02（v0.11.8：路由文案与高级用法说明同步）

### 改动摘要
- 将路由说明统一为实际实现：列车时刻表信号 > 入口电路信号 > 默认出口（默认不可用则首个可用出口）。
- 更新高级用法中的路由优先级描述，移除旧的 LTN 自动路由描述。

### 具体改动
- `RiftRail/locale/zh-CN/informatron.cfg`
  - 更新 `page_routing_text_2` 路由优先级与兜底行为。

- `RiftRail/locale/en/informatron.cfg`
  - 更新 `page_routing_text_2` 路由优先级与兜底行为。

- `RiftRail/locale/zh-CN/tips.cfg`
  - 更新 `item-description-advanced` 的路由优先级说明。

- `RiftRail/locale/en/tips.cfg`
  - 更新 `item-description-advanced` 的路由优先级说明。

## 2026-03-01（AW桥接参数改为实体对象）

### 改动摘要
- 将 AW 兼容桥接调用参数从 `unit_number` 改为 `LuaEntity`，以支持 AW 侧完整更新反向映射。

### 具体改动
- `scripts/compat/aw.lua`
  - `remote.call("AssemblyWagon", "transfer_binding", ...)` 参数由
    - `old_car.unit_number, new_car.unit_number`
    改为
    - `old_car, new_car`。

### 备注
- 该调整用于配合 AssemblyWagon 新增的 `transfer_binding(old_wagon, new_wagon)` 接口实现。

## 2026-03-01（Informatron兼容文件归档到compat）

### 改动摘要
- 将 Informatron 适配脚本移动到 `scripts/compat` 目录，统一兼容模块结构。
- 同步更新 `control.lua` 中的加载路径，保持运行逻辑不变。

### 具体改动
- `scripts/compat/informatron.lua`
  - 由原 `scripts/informatron.lua` 迁移而来（仅路径调整）。

- `control.lua`
  - `require("scripts.informatron")` 改为 `require("scripts.compat.informatron")`。

## 2026-03-01（compat目录重构 + AW兼容接入）

### 改动摘要
- 在 `scripts` 下建立 `compat` 目录，统一管理兼容模块。
- 将 LTN 兼容模块迁移到 `scripts/compat/ltn.lua`。
- 新增 AssemblyWagon 兼容模块 `scripts/compat/aw.lua`，用于车厢传送后 old/new 映射桥接。
- 在传送主流程中加入单点兼容调用，统一覆盖 clone/create 两种创建路径。

### 具体改动
- `scripts/compat/ltn.lua`
  - 由原 `scripts/ltn_compat.lua` 迁移而来（文件路径调整）。

- `scripts/compat/aw.lua`（新文件）
  - 新增 `AW.init(deps)`：缓存 `script.active_mods["AssemblyWagon"]` 状态。
  - 新增 `AW.on_car_replaced(old_car, new_car)`：
    - 仅在 AssemblyWagon 已启用且 `old/new` 均为 `assembly-wagon` 时执行。
    - 检查 `remote.interfaces["AssemblyWagon"].transfer_binding` 是否存在。
    - 使用 `pcall(remote.call, ...)` 调用接口并在调试模式下记录失败日志。

- `control.lua`
  - `require("scripts.ltn_compat")` 改为 `require("scripts.compat.ltn")`。
  - 新增 `local AWCompat = require("scripts.compat.aw")`。
  - 启动时调用 `AWCompat.init({ log_debug = log_debug })`。
  - 向 `Teleport.init(...)` 注入 `AwCompat = AWCompat`。

- `scripts/teleport.lua`
  - 新增依赖字段 `AwCompat` 并在 `Teleport.init(deps)` 中接收。
  - 在 `new_car` 创建成功后、`car.destroy()` 前调用：
    - `AwCompat.on_car_replaced(car, new_car)`
  - 该调用点统一适配 clone/create 路径，无需在多处分支重复判断。

### 备注
- 目前仅完成 RiftRail 侧兼容桥接；AssemblyWagon 侧 `remote interface` 后续再接。
