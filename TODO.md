# Rift Rail Development Plan

---

## ⏳ To Do (Unfinished Tasks)

-   [ ] Develop a complete GUI overhaul (Targeting v1.0.0).
-   [ ] Research and implement technology unlocks for Many-to-One and One-to-Many features.
-   [ ] Add an optional setting to make teleportation consume electricity.
-   [ ] (Advanced) Draw connection lines between portals on the map view.
-   [ ] (Advanced) Display the portal network topology on the minimap.
-   [ ] Add blueprint support for links to auto-restore connections when pasting paired portals.
-   [ ] Expand the in-game Tips & Tricks/Factoriopedia content with a dedicated "UPS Optimization Guide".
-   [ ] Apply different textures, building coatings, or core styles based on the current planet (Space Age integration).
-   [ ] Replace current AI-generated textures with high-quality custom art (Milestone for v1.0.0 release).
-   [ ] Introduce technology upgrades to increase the maximum allowed paired targets (currently hardcoded to 5).
-   [ ] (Low Priority) Add sound and visual effects for teleportation events (without impacting UPS).
-   [ ] (Low Priority) Add visual status indicators (e.g., lights) for portals to show idle/active states.


---

## ✅ Done (Completed Tasks)

-   [x] Overhauled the core architecture to support Many-to-Many (N-to-M) connections.
-   [x] Implemented Many-to-One (Convergence) support.
-   [x] Implemented One-to-Many (Divergence) support.
-   [x] Built a smart routing system (LTN auto-routing & player signal control).
-   [x] Redesigned the GUI with a dual-mode interface (Management/Addition).
-   [x] Created a dedicated module for all save game migrations.
-   [x] Replaced legacy Cybersyn v1 support with native Cybersyn 2 compatibility.
-   [x] Updated the Mod Portal description and FAQ.
-   [x] Added in-game migration notification messages.
-   [x] Cleaned up all deprecated comments and debug logs from the code.
-   [x] Standardized version numbers in file headers.
-   [x] Expanded native Clone API activation conditions (Same-Axis Optimization) to further reduce UPS consumption.
-   [x] Adjusted the portal recipe balance for the Space Age (SA) environment.
-   [x] Added a second dedicated demo scenario to explain pairing logic and workflow.
-   [x] Optimized the file structure and recipe balancing across various mod environments (SA, SE, K2, SE+K2) - Special thanks to Ldmf for this contribution!
-   [x] Added Informatron documentation and native Tips & Tricks integration.
-   [x] Added per-portal operation archive / telemetry tracking in the GUI.
-   [x] Added a statistics counter for "Total Trains Teleported" in the GUI.
-   [x] Added runtime-configurable debug commands (`/rr-prof` one-click profiler and `/rr-cs2` route cache viewer) with zero idle overhead.
-   [x] Overhauled cross-surface logistics notifications (aggregated summaries, pure `[img=...]` icon display, and rich-text rename whitelist fix) and added remote topology query/print APIs.
-   [x] Added exit consist integrity guard during mid-transfer carriage removal.
-   [x] Optimized the teleport system to stay dormant when no transfer task is active, reducing idle UPS cost.
-   [x] Improved old-save stability, destroy tracking, and migration reliability.

---

## 🛠️ Ongoing (Continuous Maintenance)

-   [ ] Keep English and Chinese localizations synchronized.
-   [ ] Add support for additional languages (multi-language localization).
-   [ ] Respond to community feedback and fix bugs.
-   [ ] Continuously monitor UPS impact.

# Rift Rail 开发计划

---

## ⏳ 未完成 (To Do)

-   [ ] 制作一套全新的 GUI（迈向 1.0.0 版本）。
-   [ ] 研究并实装用于解锁“多对一”和“一对多”功能的科技。
-   [ ] 添加一个可选设置，使传送消耗电力或其他资源。
-   [ ] (高级) 在地图视图上绘制已连接传送门之间的连线。
-   [ ] (高级) 在小地图上显示传送网络拓扑。
-   [ ] 新增蓝图保存配对关系功能，支持在复制粘贴时自动恢复传送门之间的连接。
-   [ ] 在不同的星球使用不同的贴图、建筑涂装或核心样式（支持 SA 太空时代）。
-   [ ] 用高质量的自定义贴图替换目前的 AI 生成贴图（完成此项即可发布 1.0.0 正式版）。
-   [ ] 引入科技升级，用于提升建筑可配对的目标数量上限（目前硬编码限制为 5）。
-   [ ] (低优先级) 为传送事件添加不影响 UPS 性能的音效和视觉特效。
-   [ ] (低优先级) 为传送门添加工作状态指示灯（如空闲、激活等视觉反馈）。

---

## ✅ 已完成 (Done)

-   [x] 重构核心架构，支持多对多 (N-to-M) 连接。
-   [x] 实现多对一 (汇流) 功能。
-   [x] 实现一对多 (分流) 功能。
-   [x] 构建智能路由系统（LTN 自动路由 & 玩家信号控制）。
-   [x] 重新设计双模式（管理/添加）GUI 交互界面。
-   [x] 创建专用模块，处理所有存档的自动迁移。
-   [x] 以原生 Cybersyn 2 兼容方案替换旧版 Cybersyn v1 支持。
-   [x] 更新 Mod Portal 描述和 FAQ。
-   [x] 添加游戏内迁移提示消息。
-   [x] 清理代码中所有废弃的注释和调试日志。
-   [x] 统一文件头部的版本号注释。
-   [x] 扩展原生 Clone API 的触发条件（同向放置优化），进一步降低列车传送时的 UPS 消耗。
-   [x] 调整 Space Age (SA) 环境下的传送门配方平衡（卫星数量增加至 2 个）。
-   [x] 新增第二个演示场景，专门演示传送门的配对逻辑与操作流程。
-   [x] 优化文件结构以及各模组环境（SA, SE, K2, SE+K2）的配方平衡（特别感谢 Ldmf 提交的代码与贡献！）。
-   [x] 添加对信息稽器人模组的支持，可在其中查看模组使用说明。
-   [x] 添加游戏原生“提示与技巧 (Tips & Tricks)”系统集成。
-   [x] 为 GUI 增加每个传送门的运行档案 / 遥测统计能力。
-   [x] 在 GUI 中为“累计传送列车”添加统计计数器。
-   [x] 新增可游戏中动态切换的调试工具箱（`/rr-prof` 一键性能探针与 `/rr-cs2` 路由缓存查看，默认关闭零开销）。
-   [x] 重构跨地表物流通知（多对多聚合摘要、纯图标 `[img=...]` 展示与改名富文本标签白名单修复），并新增配对拓扑查询与快捷打印接口。
-   [x] 新增传送中途出口编组完整性守卫，防止出口车厢被拆时继续生成导致裂车。
-   [x] 优化传送系统的激活机制：没有传送任务时进入休眠，降低空闲 UPS 开销。
-   [x] 提升旧存档升级、销毁追踪与迁移逻辑的稳定性。

---

## 🛠️ 持续维护 (Ongoing)

-   [ ] 保持本地化文件的同步。
-   [ ] 新增对其他语言的支持（多语言本地化）。
-   [ ] 响应社区反馈并修复 Bug。
-   [ ] 持续监控 UPS 消耗。
