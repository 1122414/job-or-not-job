# 图形取证窗口的启动覆盖

信号：工具在_initialize调用root.hide后，最终root.visible仍为true；运行中再次隐藏报“Can't change visibility of main window”。用户已明确要求自动开发不得抢前台或鼠标。

2026-09-29本机Godot4.7.1观察：C3b首轮八张图可以生成，但根窗口隐藏状态不成立。运行中hide被引擎拒绝；仅在_initialize设置最小化仍被启动过程覆盖。此前步骤中的根窗口状态不能据此写成隐藏成功。

处理：初始化时通过Window和DisplayServer设置不可聚焦；在首次deferred run之前再次设置最小化，关闭根输入，仅将合成事件送入SubViewport。取证开始检查最小化/不可聚焦/鼠标可见，结果记录实际root.has_focus和窗口模式。不要改游戏的玩家主动鼠标接管规则，也不要通过激活窗口来截图。

支持案例：tools/render_character_candidates.gd的background_run，tools/render_city_response.gd的窗口断言和八阶段图；最后一次观察root_minimized=true、root_focused=false、pointer_visible=true。tests/full_route_test.gd采用同样启动顺序。仅本机当前引擎验证一次；其他平台需重新测原生窗口行为。最小化与隐藏不同，证据分别记录，不替换历史事实。

## 2026-12-29　毕业生第二版 · 最小化、按键与动作时序

[样板拍摄脚本](../../../tools/graduate/office.gd)复用了最小化和无焦点守卫。需要额外区分两个问题。

- 禁用根窗口输入后，玩家物理步仍会用 `Input.get_vector` 轮询动作。隔离测试中调用 `Input.parse_input_event` 合成物理 W，角色从工位起身并失去键盘目标。只在拍摄进程移除移动、跳跃和跑步事件绑定，保留脚本主动调用的 `Input.action_press("forward")`。第二轮合成 W 时工位和沙发均保持坐姿，随后主动行走仍生效。不能据此断言此前一次未记录输入的失败一定是按键造成。
- 窗口最小化时，单独等候 `frame_post_draw` 可能使物理步继续推进。有一次行走检查通过，实际截图变成待机，随后街头对话失败。直接从 `process_frame` 延后调用 `force_draw(false)` 能拍摄，但比正常帧末的手部顶点位置最多差约 30 mm。先用零秒计时器等本帧动画混合结束，再延后发起绘制，核对完成信号和物理步编号。最终五个镜头的主网格与原成功样本一致，显式绘制和原自动绘制有少量光照差异。新取样方法在开启和关闭自动渲染时均得到一致的图像、几何和键盘记录。

Godot 4.7.1、Metal、固定 60 帧下经四次[实机复测](../../evidence/2026-12-29-graduate-v2/README.md)。保持窗口最小化、无焦点和指针可见。仅适用于离屏取证，不能据此推断正常游戏帧率。
