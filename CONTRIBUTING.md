# Contributing to Rift Rail

First of all, thank you for your interest in contributing to Rift Rail!
To ensure the stability and performance of the mod, as well as to keep the codebase clean and maintainable, please briefly review the following development guidelines before submitting a Pull Request.

## 1. Core Philosophy: Performance First
Rift Rail involves complex hardcore mechanisms such as cross-surface/cross-planet real-time train teleportation. Therefore, **UPS (Updates Per Second) performance is our highest priority**.
When writing logic, especially in high-frequency loops like `on_tick`, always try to minimize Lua GC (Garbage Collection) pressure and redundant engine API calls. It is acceptable to sacrifice some code simplicity if it leads to performance gains.

## 2. Global Data Lifecycle Management
We have implemented a strict separation between "New Game Initialization" and "Old Save Migration" for global data (`storage`). Please try to follow this paradigm:
* **Single Root-Key Manifest**: All root keys are declared in `ROOT_STORAGE_SCHEMA` in `state.lua`. Each entry declares both the `new_game` default and the `legacy` patch value. `State.setup_new_game()` and `State.patch_missing_root_tables()` only iterate this manifest, so adding a root key means adding exactly one entry instead of editing both functions separately.
* **Table Factories**: Table defaults must be factories (for example `function() return {} end`), never shared table literals, so every initialization receives a fresh table.
* **Avoiding Lazy Initialization**: Please try to **avoid** writing lazy defensive code like `storage.xxx = storage.xxx or {}` inside business logic (e.g., `teleport.lua`, `builder.lua`). Let `state.lua` act as the single source of truth for the data structure.
* **Repair, Don't Create, in Migrations**: If an old save may contain inconsistent data (for example one of two mirrored containers is empty), repair it in a dedicated migration task. Migrations must not create root tables; that is the manifest's job.
* **Adding Fields to Existing Entities**: If you need to add a new internal state field to existing portals, try to write a dedicated migration task in `migrations.lua` instead of checking it at runtime.
* **Migration Flag Upgrade Rule**: If a released version has already written a migration flag (for example `v1`) into player saves, and you later need to correct that migration, do not keep using the same flag. Instead, clear the old flag/state through a `State` cleanup function, switch that migration to a brand-new flag (for example `v2`), and declare the new flag's new-game value in `ROOT_STORAGE_SCHEMA` (which `State.setup_new_game()` applies). In other words: the migration function itself may be reused, but the persisted flag it relies on must be upgraded.
* **Log Only Real Changes**: A migration that only reshapes in-save data should detect whether anything actually changed and log only when it did. Never print unconditional "started/completed" messages.
* **Flags Are for One-Shot Work**: Reserve persisted migration flags for expensive, non-idempotent, or externally visible operations (remote calls, re-registering engine callbacks, full-map rebuilds). Cheap, idempotent data migrations should detect their work from the data itself.
* **Subsystem Ownership**: Migrations orchestrate. Do not reimplement subsystem protocols inside `migrations.lua`; delegate to the owning module (for example `CS2.reset_topology()` or `Builder.rebuild_destroy_tracking()`) so runtime and migration produce identical structures.

## 3. Compatibility Modules (Compat) Design
When writing compatibility code for third-party mods (like LTN, Cybersyn 2):
* **Stub Module Pattern**: We highly recommend using the "Stub Module" pattern. Check if the mod is installed at the very top of your compat file. If not, directly return an empty shell of functions.
* **Reduce Defensive Programming**: Thanks to the stub pattern, you should minimize redundant `is_mod_active()` checks inside the actual execution functions. This squeezes out maximum performance, especially for high-frequency event callbacks (like dispatcher updates).
* **Complete Stub API**: The stub module must expose the same public function names as the real module (even if some are no-ops). Callers can then invoke the API unconditionally, and `active_mods` checks stay at the file boundary only.

## 4. High-Frequency Loops and Event Optimization
* **Encourage Caching**: When looking up entities, try to use `unit_number` as a dictionary key for O(1) lookups. Traversal searches are acceptable only as a fallback when `unit_number` is strictly unavailable.
* **Event Filtering**: When registering native events (e.g., `on_entity_died`, `on_player_mined_entity`), it is **strongly recommended** to attach `filters`. We must strictly prevent irrelevant global events (like biters dying) from triggering our logic.

## 5. Verification Before Submitting
* Run `luac -p` on every modified `.lua` file.
* Run `git diff --check` to catch whitespace errors.
* For migration or `storage` schema changes, prefer an offline Lua harness that stubs `storage`, `script`, `log`, and `game`, and compare the result against the previous implementation. Engine-dependent behavior still needs an in-game check.

## 6. Development Log (Optional)
* If your PR includes logic changes, it is **encouraged** (but not strictly required) to add a brief description of your changes at the top of the `DEV_CHANGES.md` file. You can write this log in English, Chinese, or any language you are comfortable with—others can simply use translation tools to read it.

---
---

# 参与 Rift Rail 贡献指南

首先，非常感谢你有兴趣为 Rift Rail 贡献代码！
为了保证模组的绝对稳定与极速性能，同时也为了保持代码库的整洁与可维护性，在提交 Pull Request 之前，请花一点时间阅读以下的开发指南。

## 1. 核心理念：性能第一优先 (Performance First)
Rift Rail 涉及跨星系实时列车传送等硬核机制。因此在编写任何逻辑时，**UPS（游戏每秒更新次数）开销是我们最优先考量的指标**。
在编写高频循环（特别是 `on_tick`）时，请尽量减少 Lua GC（垃圾回收）压力和冗余的底层 API 调用。只要能提升核心性能，适度牺牲一些代码的精简度是完全可以接受的。

## 2. 全局数据生命周期管理
我们对全局数据（`storage`）实行了严格的“新档创世”与“旧档兜底”分离的规范。请尽量遵循此范式：
* **唯一根表清单**：所有根键统一声明在 `state.lua` 的 `ROOT_STORAGE_SCHEMA` 中。每个条目同时声明 `new_game` 默认值与 `legacy` 补丁值，`State.setup_new_game()` 与 `State.patch_missing_root_tables()` 只遍历这份清单。新增根键只需加一条，不再分别修改两个函数。
* **表默认值用工厂函数**：表型默认值必须写成工厂函数（如 `function() return {} end`），不能使用共享的表字面量，确保每次初始化都得到独立的新表。
* **拒绝懒加载**：请**尽量避免**在业务代码（如 `teleport.lua`, `builder.lua`）里写 `storage.xxx = storage.xxx or {}` 这样的懒加载防卫代码。让 `state.lua` 成为数据结构的唯一“户口本”。
* **迁移只修复、不建表**：如果旧存档可能存在数据不一致（例如两个互为镜像的容器里有一个为空），应在独立迁移任务中修复。迁移不应负责创建根表，那是根表清单的职责。
* **新增内部字段**：如果需要给旧建筑补充新的状态字段，请尽量在 `migrations.lua` 中写成独立的迁移任务，而不是在运行时去动态判断。
* **迁移标记升级原则**：如果某个已发布版本已经把一个迁移标记（例如 `v1`）写进了玩家存档，而你后来又需要修正这条迁移，就不要继续沿用旧标记。正确做法是：通过 `State` 中的清理函数清掉旧标记和旧状态，把这条迁移切换到一个全新的标记（例如 `v2`），并在 `ROOT_STORAGE_SCHEMA` 中声明该标记的新档默认值（由 `State.setup_new_game()` 统一应用）。也就是说，迁移函数本体可以复用，但它依赖的持久化标记必须升级。
* **只记录真实改动**：只改写存档内数据的迁移应先判断是否真的发生了转换，有改动时才打印日志，禁止无条件输出“开始/完成”。
* **标记只用于一次性任务**：持久化迁移标记只留给昂贵、非幂等或涉及外部副作用的操作（远程调用、重新注册引擎回调、全图重建）。廉价且幂等的数据迁移应直接从数据本身判断是否还有工作。
* **子系统所有权**：迁移只负责编排，不要在 `migrations.lua` 里重复实现子系统协议；应委托给拥有该协议的模块（如 `CS2.reset_topology()`、`Builder.rebuild_destroy_tracking()`），保证运行时与迁移产出的结构一致。

## 3. 兼容性模块（Compat）的设计倾向
在编写针对第三方模组（如 LTN, Cybersyn 2）的兼容代码时：
* **推荐空壳模式（Stub Module）**：建议在文件最顶部检测是否安装了该模组。如果没有安装，请直接返回一个包含空函数的壳模块。
* **减少防卫式编程**：依托于空壳模式，在实际的业务函数内部，请尽量减少冗余的 `is_mod_active()` 检查。这能进一步压榨高频事件（如调度器派单更新）的回调性能。
* **空壳接口要完整**：空壳模块必须暴露与真实模块同名的公开函数（即使是空实现）。这样调用方可以无条件调用接口，`active_mods` 判断只保留在文件边界。

## 4. 高频循环与事件优化
* **鼓励缓存查找**：在进行实体查询时，尽量使用 `unit_number` 作为字典键来进行 O(1) 查找。但在确实无法获取 `unit_number` 的特殊场景下，遍历查找也可作为兜底方案。
* **强制事件过滤**：注册原生事件（如 `on_entity_died`, `on_player_mined_entity`）时，**强烈建议**带上 `filters` 过滤器。坚决不能让全图无关实体（如杀虫子、砍树）的事件卡进我们的逻辑处理流中。

## 5. 提交前验证
* 对每个修改过的 `.lua` 文件运行 `luac -p`。
* 运行 `git diff --check`，检查空白字符等问题。
* 涉及迁移或 `storage` 结构变更时，优先写一个离线 Lua 测试，桩掉 `storage`、`script`、`log`、`game`，并与改造前的实现做对照。依赖引擎行为的部分仍需进游戏验证。

## 6. 开发日志记录（可选）
* 如果你的 PR 包含逻辑变动，我们**鼓励**（但不强制）你在 `DEV_CHANGES.md` 文件的最顶部添加一段简短的改动说明。记录语言不限（中英文皆可），其他开发者可以通过翻译工具自行阅读。
