# 关键人物运行资源

主角、小夏、周工、阿乐采用 Blender Studio Human Base Meshes v1.4.1 的 CC0 男性半风格化基体。林岚和阿诚沿用既有 MakeHuman 派生模型。来源、指纹、骨架参考、尺寸及贴图名见 [provenance.json](provenance.json)。随 GLB 保留提取的 PNG 和 Godot 的 `.import`，以复现压缩、mipmap、各向异性过滤和按表面生成的 LOD。

## 按配方重建

在仓库根目录，用 Blender 4.5.9、固定三个工作线程执行下列命令。省略 `--install` 时产物只写入 `build/wave9a-core-male-cast/<角色>/`。将 `xiao_xia` 替换为 `zhou_gong` 或 `a_le` 即可重建对应角色。加入多个角色时，先部署全部 GLB，再执行一次导入并分别烘焙。

```sh
build/tools/Blender-4.5.9.app/Contents/MacOS/Blender -b --disable-autoexec -t 3 --python-exit-code 1 --python tools/build_stylized_cast.py -- --cast xiao_xia --install
godot --headless --editor --path . --import
godot --headless --path . --script tools/bake_character_animations.gd -- --cast=xiao_xia
```

[配方清单](../../../production/characters/stylized-cast.json) 控制基体、身高、体宽、下颌、面颊、眉鼻、头发、眼镜、服装裁片与配色。男体适配使用归档的 163 骨权重场。女体已有集合选择入口，Wave 9B 须先校准女体解剖标志、领口、掌心和服装权重，才能部署林岚。主角单独使用已验收的 Wave 2 静态 GLB 和 Wave 7 绑定入口。

## 复核

先用 Godot 4.7 的 Metal Forward+ 执行实拍脚本，再在 Blender 中回放其每人 100 帧的生产骨架矩阵。每个角色的 `motion.json` 和 `audit.json` 记录 GLB 指纹，可对应到该批图片与数字。

```sh
godot --path . --rendering-method forward_plus --rendering-driver metal --resolution 1920x1200 --script tests/review_stylized_cast.gd -- --isolated-startup --no-mouse-capture
build/tools/Blender-4.5.9.app/Contents/MacOS/Blender -b -t 3 --python-exit-code 1 --python tools/audit_stylized_cast.py
```

`tests/cast_resources_test.gd` 在导入后的网格上检查实际递减的 LOD 索引和压缩 mip 链，36 MiB 按每人去重后的贴图数据计算。网格、骨架、驱动开销另计。独立动作库从 60 Hz 上身动作烘焙，支撑腿、坐姿和手部接触在运行时求解。旧角色裙片及面部验收资料仍见[制作源](../../../production/characters/cc0-2026-09-29/README.md)。
