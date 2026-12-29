# 毕业生 · 男性主角三维样板

[模型](graduate.glb) · [造型参考](../../../docs/evidence/2026-10-01-protagonist-concept/male-graduate-v1.png) · [三视图、游戏镜头与验证结果](../../../docs/evidence/2026-12-29-graduate/README.md)

依据[已经选定的形象](../../../docs/2026-10-01_男性主角视觉样板与制作计划.md)制作一名刚毕业的年轻求职者，姓名留给玩家。黑色分缝短发，浅蓝灰敞襟衬衫配米白圆领内搭，袖口卷起，深灰直筒裤配米灰系带鞋。样板在制作目录内，`.gdignore` 将其排除于自动导入。启动原游戏仍是原主角。

## 文件和来源

- `graduate.glb` 内含材质、6 张贴图、163 骨、6 段动作。默认绑定姿势用于换动作，查看自然站姿请选择 `Portrait`。另有 `idle`、`walk`、`run`、`sit` 和 `work`。表情通过 `blink`、`brow_raise`、`brow_lower`、`mouth_open` 控制。表情需驱动同名的头部与口腔形变。
- 人体、皮肤底色、口腔附件、脸部形变和骨架取自项目已有的 [MakeHuman 系统资产](../cc0-2026-09-29/README.md)，依据 [CC0](../cc0-2026-09-29/source/LICENSE.ASSETS.md) 使用。[来源和校验值](../cc0-2026-09-29/provenance.json)可追溯。按原主角的骨骼静置矩阵调整颅面和眼睑，保留原手指拓扑，裤子基于 `male_casualsuit01` 的裤片改制。衣物遮挡部分只保留需要的皮肤，不能直接脱衣换装。
- [制作脚本](../../../tools/graduate/)生成发束和发丝图、球形眼球、虹膜、两层上装、袖口、领口、胸袋、扣眼、缝线、鞋底与鞋带。手指使用原生顶点权重，平滑只沿相连网格传播，保留掌心接触面。鞋跟随脚骨，未做单独的鞋底弯折。
- [项目主角动作库](../../../assets/animations/cast/README.md)中待机与走跑上身来自 Quaternius Universal Animation Library Standard（[来源](../../quaternius/standard-2025-06-10/provenance.json)和 [CC0](../../quaternius/standard-2025-06-10/LICENSE)）。下肢支撑、坐姿和触物沿用项目计算。[motions.gd](../../../tools/graduate/motions.gd)另作站姿、手指收拢和前臂旋转分配，为较宽的外衣调整待机和走路摆臂。没有替换正式动作库。
- [正脸色彩参考](portrait.png)来自内置 imagegen，以已选定的虚构人物概念板为输入。[bake_skin.py](../../../tools/graduate/bake_skin.py)在 Blender Cycles 中将它与耳后、颈部等处的 MakeHuman 肤色按面部区域混合，烘焙成 [2048 像素肤色图](skin.png)。后续建模、表情和镜头使用三维几何。未使用 2XKO 的网格、贴图或动画。

## 在项目根复建

本次使用 Godot 4.7.1、Python 3.12.7、NumPy 2.4.6、Blender 4.5.9 LTS。命令中的 `blender` 可替换为项目已有 Blender 可执行文件的绝对路径。先在完成导入的项目副本中执行。输出均在 `build/graduate-20261229/`。

```sh
out="$PWD/build/graduate-20261229"
godot --headless --path . --script tools/graduate/motions.gd -- --isolated-startup --no-mouse-capture
python3 tools/graduate/build.py --motion "$out/motion.json"
cmp "$out/graduate.glb" production/characters/graduate/graduate.glb
godot --headless --path . --script tools/graduate/review.gd -- --isolated-startup --no-mouse-capture --model="$out/graduate.glb"
blender --background --factory-startup --disable-autoexec --threads 7 --python-exit-code 1 --python tools/graduate/audit.py -- "$out" 96
blender --background --factory-startup --disable-autoexec --threads 7 --python-exit-code 1 --python tools/graduate/studio.py -- "$out" save front three profile back head bust neck shoes sheet turn
```

`build.py` 默认读取仓库中的 `skin.png`。若修改了面部 UV 或颜色参考，可在模型构建前运行以下两步。不同烘焙环境可能改变像素，比较字节时以仓库的肤色图为准。

```sh
blender --background --factory-startup --disable-autoexec --threads 7 --python-exit-code 1 --python tools/graduate/bake_skin.py
python3 tools/graduate/build.py --motion "$out/motion.json" --atlas "$out/skin.png"
```

单独运行 `studio.py -- "$out" save` 即能生成 `graduate.blend`。贴图已内嵌，摄影棚和角色分组。默认隐藏骨架并关闭视图叠加，便于直接看人。编辑时在大纲视图显示骨架，再开启叠加。切换坐姿动作时，骨架与衣物的形态键需要使用同一段动作的对应槽位，见 [audit.py](../../../tools/graduate/audit.py) 中的 `choose_take`。三维预览工具能同时切换这些轨道。

## 实机检查

需要图形设备。该命令在独立启动场景中临时挂接样板，沿用 [现有实机测试](../../../tests/review_live_protagonist.gd) 的入职、工位、沙发、走路和交谈流程。应同时检查退出状态与末行 `LIVE_PROTAGONIST errors=0`。

```sh
godot --path . --minimized --fixed-fps 60 --script tools/graduate/office.gd -- --isolated-startup --no-mouse-capture --model="$out/graduate.glb"
```

独立文件的坐姿、打字按 460 mm 座面和虚拟键盘制作，`seated_fold` 负责衣摆，`seated_support` 补偿裤装臀腿体积。实机使用原游戏动作、座椅适配和双手求解，按座位状态驱动 11 片衣摆。固定座高的裤装修形会在较高的办公椅上产生穿插，因此在实机检查中关闭。动态读取 GLB 后为纹理补充多级贴图，发丝使用透明裁切与覆盖抗锯齿。

本样板以单人近看为目标。批量应用前需做细节层级、材质合并和目标设备性能测试，并在全部交互动作下复查手指、衣物和坐具。

## 内置 imagegen 的面部色彩参考提示词

```text
Use case: identity-preserve. Asset type: one high-resolution photographic head colour reference for 3D game character texturing. Match the original fictional adult male graduate shown in the provided character board, especially the close-up on the right. Create ONE single, centered, square, straight front-view of his face, looking exactly into camera with no head tilt, no yaw, no smile and lips gently touching. Orthographic flat 180 mm lens photogrammetry capture. Frame as tightly as possible from his hairline to a tiny bit below the chin, include both whole ears and both sides of cheeks at equal sizes, eyes horizontally level. His hair must be brushed back away from forehead, temples and face for this technical texture study, no loose strands anywhere on the skin. No headwear. Preserve the same young adult East Asian features, age about 23, gentle level dark brows, slim almond eyes with real eyelids, nose width and mouth shape and softly squared jaw. Extremely uniform, soft, shadow-free cross-polarized albedo capture suitable for a 3D texturing artist: no directional light gradient, no shiny highlights, no hard shadows under nose or eyebrows, remove light reflections. Retain fine pores, natural clean-shaven skin pigmentation, soft lip colour, original warm complexion and subtle natural variation. Neutral uniform medium grey backdrop. No retouching, makeup, plastic smoothing, grids, text, multiple views or graphics. If any clothing is visible, keep the ivory crew-neck T-shirt and powder-blue overshirt.
```
