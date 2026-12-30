# 毕业生 · 男性主角三维样板

[第三版可动模型](graduate-v3.glb) · [跑步前后对照](../../../docs/evidence/2026-12-30-graduate-run/README.md) · [第三版造型与实测](../../../docs/evidence/2026-12-29-graduate-v3/README.md) · [第二版模型](graduate-v2.glb) · [第二版实测与镜头](../../../docs/evidence/2026-12-29-graduate-v2/README.md) · [第一版模型](graduate.glb) · [造型参考](../../../docs/evidence/2026-10-01-protagonist-concept/male-graduate-v1.png) · [第一版检查](../../../docs/evidence/2026-12-29-graduate/README.md)

依据[已经选定的形象](../../../docs/2026-10-01_男性主角视觉样板与制作计划.md)制作一名刚毕业的年轻求职者，姓名留给玩家。黑色分缝短发，浅蓝灰敞襟衬衫配米白圆领内搭，袖口卷起，深灰直筒裤配米灰系带鞋。样板在制作目录内，`.gdignore` 将其排除于自动导入。游戏已使用第三版毕业生。正式资源由独立 GLB 派生，保留[独立模型](graduate-v3.glb)供查看和复建。

## 2026-12-30 跑步调整

当前 `graduate-v3.glb` 只更新了 `run`。需要原跑姿时，取提交 `e701406` 的同名文件与同版脚本。两版的外观、绑定与另外五段动作相同。见[同机位落地对照](../../../docs/evidence/2026-12-30-graduate-run/landing.png)与[实机跑步](../../../docs/evidence/2026-12-30-graduate-run/06_street_run.png)。

- 独立 GLB 在原地跑一整轮为 0.70 秒，包含左右各一步。按 3.44 m/s 移动时使用 1 倍速，一轮前进 2.408 m。与其他速度匹配时，按实际速度除以 3.44 设置播放倍率。
- 正式玩家和 `office.gd` 都保留游戏原有 1 秒动作和 `HumanVisual` 的变速逻辑。按住加速键时速度为 5.5 m/s，一轮约 0.625 秒。它使用另一条匹配长步幅的脚踝轨迹，避免把预览的步频再次叠加。
- `audit.py` 每轮检查 480 个跑步时刻，包含烘焙关键帧之间的插值。检验双脚支撑、腾空、膝角变化、肘部外张与同侧上臂和大腿的摆动方向。具体数据见[跑步复核](../../../docs/evidence/2026-12-30-graduate-run/README.md)。

## 第三版

先看 [近景](../../../docs/evidence/2026-12-29-graduate-v3/study.png) 与 [同机位的两版对照](../../../docs/evidence/2026-12-29-graduate-v3/README.md#造型对照)。第三版调整发旋、额角与后颈的发流，发根投到头部的实际三角面。重塑眼裂、鼻梁、唇缘、下颌和耳轮，面颊、额头和嘴唇分别控制粗糙度。衬衫翻领更贴身，袖子和裤腿在关节附近留出活动空间。十指保留原骨骼，放松、摆臂、跑步、坐姿和敲键各有自己的指节姿势。

`graduate-v3.glb` 与前两版并存。复建第二版请使用 `c3bf084` 对应的脚本和说明。[review.gd](../../../tools/graduate/review.gd) 默认查看独立第三版。[office.gd](../../../tools/graduate/office.gd) 默认检查游戏安装的主角。两者均接受 `--model=` 以便对照指定的独立模型。

## 第二版

第二版保留第一版的角色身份、主角骨架和掌心接口。重做分缝和两鬓，用曲面上的三角形重心坐标固定眉毛与上睫毛，让它们跟着抬眉和闭眼移动。放松肩肘和下垂的手，卷袖、内搭、裤脚和鞋面按所在部位增加褶皱与磨损。保留第一版模型和肤色图。需要复建第一版时请使用 `eb9c2cd` 的脚本和说明。

## 文件和来源

- `graduate-v3.glb` 共 41,218,904 字节，含 320,426 个三角形、49 个蒙皮网格、28 个材质、22 张内嵌图像、163 根骨骼和 6 段动作。默认绑定姿势用于换动作，查看自然站姿请选择 `Portrait`。第 0 秒是放松站姿，第 2 秒轻转头看向镜头，4 秒回到原位。另有 `idle`、`walk`、`run`、`sit` 和 `work`。表情通过 `blink`、`brow_raise`、`brow_lower`、`mouth_open` 控制。表情要同时驱动所有具有同名形态键的网格，包括眼睑上的毛发和口腔附件。
- 人体、皮肤底色、口腔附件、脸部形变和骨架取自项目已有的 [MakeHuman 系统资产](../cc0-2026-09-29/README.md)，依据 [CC0](../cc0-2026-09-29/source/LICENSE.ASSETS.md) 使用。[来源和校验值](../cc0-2026-09-29/provenance.json)可追溯。按原主角的骨骼静置矩阵调整颅面和眼睑，保留原手指拓扑，裤子基于 `male_casualsuit01` 的裤片改制。衣物遮挡部分只保留需要的皮肤，不能直接脱衣换装。
- [制作脚本](../../../tools/graduate/)生成发束、发丝、眉毛、上睫毛、球形眼球、虹膜、两层上装、袖口、领口、胸袋、扣眼、缝线、鞋底与鞋带。手指使用原生顶点权重，平滑只沿相连网格传播，保留掌心接触面。鞋跟随脚骨，未做单独的鞋底弯折。
- [项目主角动作库](../../../assets/animations/cast/README.md)中待机与走跑上身来自 Quaternius Universal Animation Library Standard（[来源](../../quaternius/standard-2025-06-10/provenance.json)和 [CC0](../../quaternius/standard-2025-06-10/LICENSE)）。下肢支撑、坐姿和触物沿用项目计算。[motions.gd](../../../tools/graduate/motions.gd)另作站姿、手指收拢和前臂旋转分配，为较宽的外衣调整待机和走路摆臂。没有替换正式动作库。
- [正脸色彩参考](portrait.png)来自内置 imagegen，以已选定的虚构人物概念板为输入。[bake_skin.py](../../../tools/graduate/bake_skin.py)在 Blender Cycles 中将它与耳后、颈部等处的 MakeHuman 肤色按面部区域混合，烘焙成 [第二版 2048 像素肤色图](skin-v2.png)。后续建模、表情和镜头使用三维几何。未使用 2XKO 的网格、贴图或动画。
- 织物、皮肤、发束和鞋面的细节通过切线空间法线贴图表现。按 [glTF 2.0 的顶点属性与材质规范](https://registry.khronos.org/glTF/specs/2.0/glTF-2.0.html) 写入切线、法线和图像，在 Godot 动态加载时按 [StandardMaterial3D 的纹理过滤和透明设置](https://docs.godotengine.org/en/stable/tutorials/3d/standard_material_3d.html) 补齐缩放层级。

- 第三版沿用第二版的肤色图，并生成新的 2048 × 2048 皮肤微表面法线和 512 × 512 粗糙度贴图。绿色通道控制粗糙度，蓝色通道控制金属度，见 [glTF 的金属度与粗糙度定义](https://registry.khronos.org/glTF/specs/2.0/glTF-2.0.html#metallic-roughness-material)和 [Godot BaseMaterial3D](https://docs.godotengine.org/en/stable/classes/class_basematerial3d.html)。13 种纯色辅料共用一张 256 × 16 的 `Detail colours` 色板。这样眉睫等部件在默认编辑器导入时也有生成切线所需的 UV。骨骼索引与顶点色使用 8 位存储，权重和表情位移仍为浮点数。

## 在项目根复建第三版

本次使用 Godot 4.7.1、Python 3.12.7、NumPy 2.4.6、Blender 4.5.9 LTS。命令中的 `blender` 可替换为项目已有 Blender 可执行文件的绝对路径。先在完成导入的项目副本中执行。输出均在 `build/graduate-20261230-run/`。若是新副本，在首次打开 Godot 前先建立 `build/.gdignore`，避免重复导入构建产物。

```sh
mkdir -p build
test -e build/.gdignore || touch build/.gdignore
out="$PWD/build/graduate-20261230-run"
godot --headless --path . --script tools/graduate/motions.gd -- --isolated-startup --no-mouse-capture
python3 tools/graduate/build.py --motion "$out/motion.json"
cmp "$out/graduate.glb" production/characters/graduate/graduate-v3.glb
godot --headless --path . --script tools/graduate/review.gd -- --isolated-startup --no-mouse-capture --model="$out/graduate.glb"
blender --background --factory-startup --disable-autoexec --threads 7 --python-exit-code 1 --python tools/graduate/audit.py -- "$out" 120
blender --background --factory-startup --disable-autoexec --threads 7 --python-exit-code 1 --python tools/graduate/studio.py -- "$out" save front three profile back head bust neck shoes face hand match study side nape sheet turn
```

`studio.py` 支持在最后加 `--metal`，用于本机的 Metal 渲染。保存的 Blender 工程使用默认设备。`build.py` 默认读取仓库中的 `skin-v2.png`。若修改了面部 UV 或颜色参考，可在模型构建前运行以下两步。不同烘焙环境可能改变像素，比较字节时以仓库的肤色图为准。

```sh
blender --background --factory-startup --disable-autoexec --threads 7 --python-exit-code 1 --python tools/graduate/bake_skin.py
python3 tools/graduate/build.py --motion "$out/motion.json" --atlas "$out/skin.png"
```

单独运行 `studio.py -- "$out" save` 即能生成 `graduate.blend`。贴图已内嵌，摄影棚和角色分组。默认隐藏骨架并关闭视图叠加，默认使用三分之四侧面相机。`bust` 复用第一版半身机位和布光。`match` 在第 48 帧使用参考图方向的主光和略低的机位，与第二版相同。`study` 是同一帧的近景，`side` 与 `nape` 展示耳廓和后脑。编辑时在大纲视图显示骨架，再开启叠加。切换坐姿动作时，骨架与衣物的形态键需要使用同一段动作的对应槽位，见 [audit.py](../../../tools/graduate/audit.py) 中的 `choose_take`。三维预览工具能同时切换这些轨道。

### 验证独立导入

[check_import.gd](../../../tools/graduate/check_import.gd) 只依赖 Godot 和待测文件。新建临时项目，按默认配置导入，再重新加载生成的场景。导入日志应无 `ERROR:`，检查末行应有 `GRADUATE_IMPORT` 及 `failures=0`。此步骤可以识别动态加载会遗漏的 UV、切线和皮肤绑定问题。

```sh
trial="$(mktemp -d)"
printf '%s\n' 'config_version=5' '[application]' 'config/name="Graduate import check"' > "$trial/project.godot"
cp production/characters/graduate/graduate-v3.glb "$trial/graduate.glb"
cp tools/graduate/check_import.gd "$trial/"
godot --headless --path "$trial" --import
godot --headless --path "$trial" --script check_import.gd
```

### 只看跑步循环

```sh
blender --background --factory-startup --disable-autoexec --threads 4 --python-exit-code 1 --python tools/graduate/studio.py -- "$out" --run-loop
```

单独执行这条命令会生成 `graduate-run.blend`。在导入前将帧率设为 60，打开后按空格即可循环。播放范围是 0–41 帧，第 42 帧与第 0 帧姿势相同，只用作闭环关键帧。

### 一键播放的动作工程

在同一目录另存带非线性动画轨道的 `graduate-motion.blend`。使用 Blender 4.5 打开，按空格播放，或在时间轴跳到下列任一镜头。所有动作、相机、布景和表情都可编辑。无需打开脚本执行权限。

```sh
blender --background --factory-startup --disable-autoexec --threads 2 --python-exit-code 1 --python tools/graduate/reel.py -- "$out"
```

| 帧区间，24 帧/秒 | 内容 |
| --- | --- |
| 0–47 | 转头和眨眼 |
| 48–95、96–143 | 原地走路、跑步 |
| 144–179 | 坐姿，双手放在腿上 |
| 180–215、216–251 | 打字全身和双手近景 |

各段之间为剪切，未制作起坐过渡。椅子、桌子和键盘只用于展示空间位置，不随 GLB 导出。打开 `Graduate | sequence` 可在非线性动画编辑器中修改分段。更改长度时，最后一帧属于当前片段，下一段从后一帧开始。重复动作保持原速。

## 正式玩家与游戏动作

[安装步骤及资源说明](../../../assets/characters/cast/README.md) · [本次检查记录](../../../docs/evidence/2026-12-30-graduate-playable/README.md)

[安装脚本](../../../tools/graduate/install.py)去掉展示动作和固定 460 mm 座高的裤装修形，合并两处同材质小裁片。运行时使用 47 个表面，九片下摆按座高混合两种修形。22 张贴图放在 GLB 旁的 `graduate/`，复制运行模型时应一起保留。导入时使用仓库内的压缩、多级贴图和网格细节层级设置。为保证独立文件可重复制作，导出动作使用固定的参考座椅和掌心基准。实机仍从当前人物和道具读取接触点。

以下命令使用正式玩家，保留独立展示文件。第一组采集五段动作、17 个共享车转向姿势以及键帽与手指位置。第二组以脚本驱动真实场景，先保存开局视角，再隐藏界面，切换机位并按 30 帧每秒输出镜头。各场景之间会布置人物或跳到相应剧情节点。加 `--preview` 可稀疏取样，单组镜头可加 `--interview`、`--vehicles` 或 `--portraits`。

```sh
live="$PWD/build/graduate-runtime-check"
godot --path . --minimized --disable-render-loop --audio-driver Dummy --fixed-fps 60 --script tools/graduate/office.gd -- --isolated-startup --no-mouse-capture --output="$live/game" --motion-cycles --steering
blender --background --factory-startup --disable-autoexec --threads 4 --python-exit-code 1 --python tools/graduate/audit.py -- "$live" --live --motion-cycles --steering
godot --path . --minimized --disable-render-loop --audio-driver Dummy --fixed-fps 60 --script tools/graduate/replay.gd -- --isolated-startup --no-mouse-capture --output="$live/replay"
```

给 `replay.gd` 最后一行追加 `--check-hair` 可单独测量三层头发。迷你场景在 1.8 至 9.1 米间往返，再以两档实际相机距离运行，检查相同位置的绘制数、连续性及跑步时的层级切换。完成时应打印 `REVIEW frames=0 errors=0`。此模式不会输出分镜。

### 旧角色存档对照

[复测脚本](../../../tools/graduate/saves.gd)需要能够执行外部脚本的 Godot 4.7.1。以下两个变量均指已解压的游戏资源文件，旧包可选 `4d409ab` 的 v31 版本。正式模板在本机忽略外部脚本，因此用同版编辑器加载原 PCK。请核对各包 `build-manifest.json` 里的 `pck_sha256` 和实测值。

```sh
fixtures="$(mktemp -d)/saves"
script="$PWD/tools/graduate/saves.gd"
godot --headless --fixed-fps 60 --main-pack "$old_pack" --script "$script" -- --isolated-startup --no-mouse-capture --fixtures="$fixtures" --make-fixtures
godot --headless --fixed-fps 60 --main-pack "$new_pack" --script "$script" -- --isolated-startup --no-mouse-capture --fixtures="$fixtures"
```

写入端只接受尚不存在的绝对目录，读取端复用相同的七个文件。两次运行均须正常退出，七条 `CROSS_SAVE` 之后有 `CROSS_DONE failures=0`，且日志无引擎或脚本错误。涉及的状态为初始、两家公司工位、持键盘、驾驶、居家沙发和公交乘客。日常存档不参与。

## 对照独立模型的实机检查

需要图形设备。该命令在独立启动场景中临时挂接样板，窗口保持最小化、不可聚焦且不锁指针。当前进程清除移动、跳跃和跑步的事件绑定，避免拍摄期间收到移动键而起身。脚本仍用 `Input.action_press` 驱动行走。动画更新后主动绘制到离屏视口，检查读取图像前未跨过物理步。沿用 [现有实机测试](../../../tests/review_live_protagonist.gd) 的入职、工位、沙发、走路和交谈流程。应同时检查退出状态与末行 `LIVE_PROTAGONIST errors=0`。可选的 `--surfaces` 在每次截屏时导出形变和蒙皮后的顶点，供下一条 Blender 命令复核。

```sh
godot --path . --minimized --disable-render-loop --fixed-fps 60 --script tools/graduate/office.gd -- --isolated-startup --no-mouse-capture --model="$out/graduate.glb" --output="$out/game" --surfaces
blender --background --factory-startup --disable-autoexec --threads 4 --python-exit-code 1 --python tools/graduate/audit.py -- "$out" --live
```

为检查换动作后残留的前臂扭转，再采集工位、沙发、待机、步行和跑步五个完整周期。跑步时额外保存关节坐标和第六张街头实拍。此检查会推进时间，另存一份输出以保留前面的固定时刻。使用相同的 GLB，检查结果在 `$sweep/game/live-cycles.json`。

```sh
sweep="$out/sweep"
godot --path . --minimized --disable-render-loop --fixed-fps 60 --script tools/graduate/office.gd -- --isolated-startup --no-mouse-capture --model="$out/graduate.glb" --output="$sweep/game" --motion-cycles
blender --background --factory-startup --disable-autoexec --threads 4 --python-exit-code 1 --python tools/graduate/audit.py -- "$sweep" --live --motion-cycles
```

独立文件的坐姿、打字按 460 mm 座面和虚拟键盘制作，`seated_fold` 负责衣摆，`seated_support` 补偿裤装臀腿体积。实机复用游戏动作与座椅高度求解。[graduate_pose.gd](../../../scripts/graduate_pose.gd) 以实际键盘位置为基准调整肘腕和指节，低沙发另用 `low_seat` 和室内地毯的真实高度。独立样板有 11 片衣摆，正式玩家合并为 9 片。两者都由 [HumanVisual](../../../scripts/human_visual.gd) 按座高混合两种修形，座高从 400 到 450 mm 时逐渐从低座过渡到常规坐姿。固定座高的裤装修形会在较高的办公椅上产生穿插，因此在实机检查中关闭。动态读取 GLB 后为纹理补充多级贴图，发丝使用透明裁切与覆盖抗锯齿。

`blink.json` 记录双眼在 4 个方向、5 档闭合程度下的可见采样点数。`glance.json` 在眼球转动最大时重复这 20 组测量。`mouth.json` 记录 14 组嘴部开合与视角组合的牙齿可见性。对照时先看 `fit.json` 的独立动作，再看 `game/live-fit.json` 的五个实机时刻和 `game/keyboard.json` 的完整打字周期。两条路径的座高和手部目标不同。独立文件的走跑为原地循环，演示平地支撑时需同步匀速前移，行走 1.48 m/s，跑步 3.44 m/s。

本样板以单人近看为目标。批量应用前需做细节层级、材质合并和目标设备性能测试，并在全部交互动作下复查手指、衣物和坐具。

## 内置 imagegen 的面部色彩参考提示词

```text
Use case: identity-preserve. Asset type: one high-resolution photographic head colour reference for 3D game character texturing. Match the original fictional adult male graduate shown in the provided character board, especially the close-up on the right. Create ONE single, centered, square, straight front-view of his face, looking exactly into camera with no head tilt, no yaw, no smile and lips gently touching. Orthographic flat 180 mm lens photogrammetry capture. Frame as tightly as possible from his hairline to a tiny bit below the chin, include both whole ears and both sides of cheeks at equal sizes, eyes horizontally level. His hair must be brushed back away from forehead, temples and face for this technical texture study, no loose strands anywhere on the skin. No headwear. Preserve the same young adult East Asian features, age about 23, gentle level dark brows, slim almond eyes with real eyelids, nose width and mouth shape and softly squared jaw. Extremely uniform, soft, shadow-free cross-polarized albedo capture suitable for a 3D texturing artist: no directional light gradient, no shiny highlights, no hard shadows under nose or eyebrows, remove light reflections. Retain fine pores, natural clean-shaven skin pigmentation, soft lip colour, original warm complexion and subtle natural variation. Neutral uniform medium grey backdrop. No retouching, makeup, plastic smoothing, grids, text, multiple views or graphics. If any clothing is visible, keep the ivory crew-neck T-shirt and powder-blue overshirt.
```
