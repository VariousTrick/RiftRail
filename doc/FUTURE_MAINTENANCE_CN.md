# 后续代码整理与待验证项

本文记录传送、时刻表和几何计算中可以以后处理的整理项。除非满足对应的验证条件，这些内容不是当前必须修复的问题。

## 后续可做的低风险整理

### 传送流程

- [ ] 在 [teleport.lua](../RiftRail/scripts/teleport.lua) 的 `select_target_exit` 中，前面已经对有效的 `train_target_portal` 提前返回，因此后面的 `if not train_target_portal` 条件恒为真，可以直接读取入口电路信号。
- [ ] 在 `process_rebuild_collider` 中，`portaldata.children` 已在前面保证为表；后续 `if new_collider and portaldata.children` 可保留 `new_collider` 检查并去掉重复的 `portaldata.children` 检查。
- [ ] `Teleport.has_active_work` 对运行时全局 `storage` 的空值检查通常不可达。若以后整理该函数，可移除；这不是性能热点。
- [ ] `select_target_exit` 从队列流程调用时，列车由有效的 `waiting_car` 持有，`entry_car` 回退读取在正常状态下不会用到。删除前应再次确认所有调用点和入口会话状态不变量。

### 时刻表与内部工具

- [ ] [schedule.lua](../RiftRail/scripts/schedule.lua) 中，`Schedule.copy_schedule`、`snap_pointer_past_interrupt` 和 `cleanup_interrupt_garbage` 对 `get_schedule()` 的空值检查可依据 Factorio 2.x API 的非空返回类型考虑移除。保留对 `train.valid` 的检查；`get_records()` 的检查与此不是同一回事，不应一并删除。
- [ ] `snap_pointer_past_interrupt` 和 `cleanup_interrupt_garbage` 各自定义了一份相同的 `is_fake_interrupt` 局部函数。以后可提到模块级共用，减少重复定义。
- [ ] `cleanup_interrupt_garbage` 中 `current_index < 1` 的钳制，在有效且非空的时刻表上通常不可达；若确认索引始终来自有效的 `sched.current`，可随整理移除。`copy_schedule` 还接受 `override_index`，应单独确认调用方后再决定是否保留其钳制。
- [ ] [teleport_factory.lua](../RiftRail/scripts/teleport_system/teleport_factory.lua) 的 `transfer_driver` 会重复检查来源和克隆实体是否有效。其当前调用发生在来源车厢已验证且克隆成功之后；若确认函数没有其他调用点，可移除这两项重复检查，但保留司机对象本身的类型和有效性判断。
- [ ] [teleport_math.lua](../RiftRail/scripts/teleport_system/teleport_math.lua) 中 `calculate_speed_sign`、`get_carriage_radius` 的实体有效性检查可能与当前调用方重复。只有在确认全部调用点都已建立相同前置条件后，才考虑移除。

## 需要满足条件后再做的优化

### 会话级车厢翻转判定

在车厢进入传送门时确实位于内部直轨、车厢朝向沿轨道轴线、入口和出口方向为四个基准方向，且出口几何方向是出口门方向加 8 的前提下，可以用：

```lua
local needs_flip = ((exit_dir - entry_dir) % 16) < 8
```

该条件对应相对方向差为 0 或 4 时翻转、为 8 或 12 时不翻转。满足上述几何前提时，可在初始化传送会话时计算一次，并在后续车厢中复用。首节车厢仍需单独判断 `is_nose_in`，用于引导车决策。

实施前应验证四种相对方向及车头顺向、逆向进入。内部轨道为直轨支持这一优化；如果车厢实际处理位置可能落在外部弯道上，则不能只凭内部轨道形状推断每节车厢朝向。

### 碰撞半径

[`get_carriage_radius`](../RiftRail/scripts/teleport_system/teleport_math.lua) 当前从实体世界包围盒计算半径。若车厢在弯道上测量，轴对齐包围盒可能偏大；改用原型碰撞箱并按车厢名称缓存，可能减少保守间距，但会改变出口净空判定。

内部直轨不能证明整列车都处于直轨。只有在确认“被测的那节车厢”不会因其实际所处轨道而改变净空要求，并对原版及常用 Mod 车厢做过生成间距测试后，才考虑调整。

### 出口行驶方向缓存

`cached_intent_vector` 是首次确定路径意图时取得的方向；列车后续在外部轨道转弯时，它可能不再代表当前轨道切线。只有在长编组、出口紧接急弯或掉头弯的场景中复现了传送列车被错误反向施速，才考虑重算策略。

这部分依赖整列车在外部轨道上的位置、车头车尾方向和路径更新时机，改动前应先准备可重复的轨道布局。当前不扩展为整列车轨道几何计算。

### 门体几何缓存

普通建门流程会缓存 `blocker_position`；克隆门户会清空该值，旧存档也可能没有，因此运行时回退仍有作用。若以后要求所有几何缓存都有确定生命周期，应同时在门户克隆流程和存档迁移中补算，再移除回退，不能只删懒加载分支。

## 暂不修改

- 时刻表被清理到 0 条后调用 `go_to_station(1)`：已在游戏中测试，不会报错，保留现状。
- 车组分支的 `schedule_new.set_interrupts(...)`：可能与赋组后的同步重复，但在确认实际游戏中的中断列表同步行为之前保留。
- `entry_station_name` 对临时站的保护：可能保护传送期间由引擎或其他 Mod 插入的同名记录，暂不删除。
- 引导车偏移中的四方向分支：仅首节生成时计算一次，改成向量表主要是统一表达，不是有意义的热路径优化。
- 入口车厢位置、整列车外部轨道弯道和出口急弯的几何行为：内部传送轨道为直轨，但整列车可能同时处在不同的外部轨道区段。没有可重复的问题前，不增加整列车轨道几何推算。
