# luciole-euler

[English](README.md) · [镜像索引](../../README_zh.md)

面向昇腾 910B3 的 ARM64 原生开发与 OM 推理环境。基础镜像为固定摘要的 `openeuler/openeuler:22.03`，安装 CANN 8.5.0 Toolkit、910B 算子、NNAL 和 AMCT ACL。驱动和 Ascend 容器运行时由宿主机提供。使用前请核实驱动和固件与 CANN 8.5.0 的兼容性。

## 启动

发布后，Compose 将拉取 `ghcr.io/dkuav/luciole-euler:cann8.5.0-910b-openeuler22.03-py3.11`。以下命令在服务器的仓库根目录执行，用于首次初始化公钥目录。如果已有授权列表，请设置 `SSH_CONFIG_DIR` 指向准备好的目录，跳过密钥初始化。

```bash
cd src/luciole-euler
mkdir -p mount configs
touch configs/bash_history configs/zsh_history
sudo chown 1000:1000 mount configs/bash_history configs/zsh_history
sudo install -d -o 1000 -g 1000 -m 0700 secret
sudo install -o 1000 -g 1000 -m 0600 ~/.ssh/id_ed25519.pub secret/authorized_keys
getent group HwHiAiUser
stat -c "%g %n" /dev/davinci0 /dev/davinci_manager
docker compose pull
docker compose up -d
docker compose exec app id
docker compose exec app zsh
```

默认使用 0 号设备。启动前可设置 `ASCEND_VISIBLE_DEVICES` 更换设备。容器以 `luciole`（1000:1000，免密 sudo）身份进入 `/work`，SSH 仅在 `127.0.0.1:8103` 接受公钥认证。SSH 目录只读挂载，请只放入授权公钥。工作区和两种 shell 的历史记录保存在宿主机上。MySQL 和 NTP 默认不启动。

使用 `ssh -p 8103 luciole@127.0.0.1` 登录。沿用旧挂载时，请确保 UID 1000 可写工作区文件和历史文件，并拥有 SSH 目录和公钥列表（权限分别为 0700 和 0600）。

附加组 `HwHiAiUser` 默认 GID 为 1001。启动前请核对宿主机所选 NPU 设备的数字组 ID。若不一致，将 `image.yml` 中的 `build_args.HWHIAI_GID` 改为设备组 ID 后重新构建（直接用 Docker 构建时传 `--build-arg HWHIAI_GID=<gid>`）。

## 模型工具

在容器内使用自己的 ONNX 文件执行以下命令。输入尺寸、预处理等参数按模型补充。

```bash
python -c 'import cv2, acl, onnx, onnxruntime, amct_onnx'
atc --framework=5 --model=model.onnx --soc_version=Ascend910B3 --output=model
python -m ais_bench --model model.om --device 0
```

默认 Python 3.11 位于 `/opt/python`。AMCT ONNX 0.23.2、ONNX 1.14.0、ONNX Runtime 1.16.0、NumPy 1.24.4、protobuf 3.20.3、ONNX 编辑工具、MindStudio Probe、AIS Bench 和通用开发包共用这个环境。用 `amct_onnx calibration --help` 查看校准参数。`atc` 自动使用 `/opt/cann-python` 中厂商指定的 protobuf 版本。ONNX Script 需要更高版本的 ONNX，使用 `onnxscript-python` 执行。DNF 和 ROS 保留系统解释器。

CANN 的 `op-compile-tool` 把标准库模块 `getopt`、`inspect` 和 `multiprocessing` 声明为独立软件包。冒烟测试会验证三者可导入，且只允许这三条厂商元数据警告。使用 `python -E -m pip check` 可单独检查默认 Python 环境。

## 原生库和开发工具

- 构建时依次从滑铁卢大学、GNU 镜像分发地址和华为云下载 GNU Parallel 20250522，每个来源最多尝试两次，解压前校验 SHA-256。
- `/opt/compat/lib` 提供 `libonnxruntime.so.1.18.1`（CPU 版）、`libspdlog.so.1.11`（1.11.0）和 `libhiredis.so.1.0.0`（1.0.2）。AMCT 继续使用 Python 版 ONNX Runtime 1.16.0。
- 已编译的 ARM64 程序可通过动态链接器缓存加载 `/opt/compat/lib` 下的 `libboost_*.so.1.65.0`（不含 Python、MPI 和并行图模块）和 `libconsole_bridge.so.0.4`（0.4.4）。新项目编译时仍使用系统开发包的头文件和链接库。
- C++ 从 `$ASCEND_HOME_PATH/include` 引入 `acl/acl.h`，使用 `-L"$ASCEND_HOME_PATH/lib64" -lascendcl` 链接。正确配置设备后可在 Python 中导入 `acl`。
- CMake 和 pkg-config 默认选择 `/opt/opencv/4.9` 中带 contrib 的 OpenCV 4.9.0。Python 使用对应的 `opencv-contrib-python` wheel。Noetic 的 C++ 桥接库 `cv_bridge` 和 `rosconsole_bridge` 位于 `/opt/ros/noetic`。
- Qt 5 包含 Quick、Charts、Multimedia、SVG 和 WebEngine。SP4 在该架构上缺少 WebEngine RPM，构建时解包 Fedora 34 Qt 5.15.2 组件，旧版 ICU、re2 和 VPX 单独存放在 `/opt/qt-webengine`。WebEngine 仅用于编译可信应用，归档版 Chromium 不适合加载不可信内容。
- [RPM 清单](packages.txt) 包含 Boost、Eigen、PCL、Poco、FFmpeg、GStreamer、MySQL 和 PostgreSQL 开发库。OpenBLAS 和 LAPACK 提供原清单中 ATLAS 对应的数值计算接口。另从源码构建 pugixml、cpprestsdk、libpqxx、GStreamer Qt 和 x264 插件、Meld 与 Luciole 网络库。
- 编译器搜索路径优先选择 GCC 12，另提供显式命令 `gcc-12` 和 `g++-12`。同时保留 CMake 4.3.2 与系统 CMake。`luciole` 开发环境包含 Zsh、Neovim、tmux、Git LFS、Clang、micromamba、uv、Ruff、ty 和 pre-commit。

## 验证

构建时会在安装开发环境前以 `luciole` 身份检查免密 sudo。

按[原生构建说明](../../README_zh.md)在 Linux ARM64 上构建 `luciole-euler/cann8.5.0-910b-openeuler22.03-py3.11`。[必需的 CPU 冒烟测试](../_tests/smoke-euler.sh)检查 SSH、开发环境、C++ 链接、AMCT 校准、浮点与 INT8 模型转换。设备执行需要单独验证。

在兼容服务器的镜像目录运行[硬件测试](../_tests/npu-euler.sh)，先执行 `npu-smi info -t board -i 0` 查询 0 号板卡，再通过 Python ACL 加载 OM 并核对推理结果。

动态链接器会搜索 `/usr/local/Ascend/driver/lib64` 及其 `common` 和 `driver` 子目录。如果仍缺少 `libc_sec.so`，请分别在宿主机和容器内执行 `find /usr/local/Ascend/driver -name libc_sec.so`。如果仅宿主机有该文件，请检查 Ascend 容器运行时的驱动挂载。

```bash
docker compose exec -T app bash < ../_tests/npu-euler.sh
```
