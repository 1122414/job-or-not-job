# 关键人物运行资源

主角使用[毕业生第三版](../../../production/characters/graduate/README.md)的 MakeHuman 基体与项目自制服装。游戏版 `protagonist.glb` 依赖同目录下的 [graduate/](graduate/) 贴图，沿用 163 骨与原有动作库。完整 32 万三角面的独立展示版仍在制作源目录。运行版合并了两处同材质小裁片，保留全部 320,426 个三角面，坐姿由实际座高、脚底和衣摆共同适配。

小夏、周工、阿乐、阿诚、方总及赵总使用 Blender Studio Human Base Meshes v1.4.1 的 CC0 男性半风格化基体。林岚与许姐使用同包的女性基体。来源、指纹、骨架参考、尺寸及贴图名见 [provenance.json](provenance.json)。其中 `stylized_source` 单独保存八位同事共用的制作参考。随 GLB 保留 PNG 和 Godot 的 `.import`，以复现压缩、mipmap、各向异性过滤和按表面生成的 LOD。

## 从定稿安装主角

在仓库根目录执行。省略 `--install` 时只写入 `build/graduate-runtime/`。请保留仓库已提交的导入配置。脸、虹膜、衬衫、内搭、罗纹与裤装沿用旧主角六张贴图的资源标识，已有 Godot 缓存也能解析升级时的引用。

```sh
python3 tools/graduate/install.py --install
godot --headless --editor --path . --import
godot --headless --path . --script tools/bake_character_animations.gd -- --cast=protagonist
godot --headless --fixed-fps 60 --path . --script tests/cast_resources_test.gd
```

## 按配方重建八位同事

在仓库根目录，用 Blender 4.5.9、固定三个工作线程执行下列命令。省略 `--install` 时产物写入 `build/wave9a-core-male-cast/<角色>/`，林岚使用 `build/wave9b-lin-lan/lin_lan/`。`--cast` 接受配方清单中的八位同事。阿诚、方总、赵总、许姐的默认输出在 `build/wave10-full-office-cast/<角色>/`。加入多个角色时，先部署全部 GLB，再执行一次导入并分别烘焙。

```sh
build/tools/Blender-4.5.9.app/Contents/MacOS/Blender -b --disable-autoexec -t 3 --python-exit-code 1 --python tools/build_stylized_cast.py -- --cast xiao_xia --install
godot --headless --editor --path . --import
godot --headless --path . --script tools/bake_character_animations.gd -- --cast=xiao_xia
```

[配方清单](../../../production/characters/stylized-cast.json) 控制基体、身高、体宽、下颌、面颊、眉鼻、头发、眼镜、服装裁片与配色。男体适配使用归档的 163 骨权重场。女体独立配准五官、肩肘与腿部，沿用旧林岚原始的 163 骨 rest pose、逆绑定矩阵及身体和套裙的权重参考。来源哈希与归档路径在配方的 `rig_source` 下。需要从原件重做归档时，将 `4a3374b` 的原始 `lin_lan.glb` 路径传给 `python3 tools/archive_lin_lan_reference.py`，提取器会核对原件指纹。

## 复核

先用 Godot 4.7 的 Metal Forward+ 执行实拍脚本，再在 Blender 中回放其每人 100 帧的生产骨架矩阵。每个角色的 `motion.json` 和 `audit.json` 记录 GLB 指纹，可对应到该批图片与数字。

```sh
godot --path . --rendering-method forward_plus --rendering-driver metal --resolution 1920x1200 --script tests/review_stylized_cast.gd -- --isolated-startup --no-mouse-capture
build/tools/Blender-4.5.9.app/Contents/MacOS/Blender -b -t 3 --python-exit-code 1 --python tools/audit_stylized_cast.py
```

林岚的审图入口为 `tests/review_lin_lan.gd`，随后执行 `tools/audit_stylized_cast.py -- --cast lin_lan`。每个动作取 20 帧，以实际加载的完整皮肤检查裙装、衬衫及翻领。鞋面、鞋袢、鞋底同时对完整足部作相交检查。另用 `tests/cast_deformation_test.gd` 独立检查五个动作各 129 相位的裙摆边长。

Wave 10 使用 `tests/review_full_office_cast.gd` 采集两家公司实景与四人的五种动作。同样的 Blender 命令追加 `-- --cast <角色> --output build/wave10-full-office-cast` 即可用对应 GLB 指纹复查。`tests/hand_contact_test.gd` 另以面试动作 257 个相位检查手机侧缘到实际蒙皮的距离。

`tests/cast_resources_test.gd` 在导入后的网格上检查实际递减的 LOD 索引和压缩 mip 链，36 MiB 按每人去重后的贴图数据计算。网格、骨架、驱动开销另计。独立动作库从 60 Hz 上身动作烘焙，支撑腿、坐姿和手部接触在运行时求解。旧角色裙片及面部验收资料仍见[制作源](../../../production/characters/cc0-2026-09-29/README.md)。
