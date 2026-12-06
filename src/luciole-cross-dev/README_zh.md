# Luciole 交叉编译开发镜像

[English](README.md)

两个 `linux/amd64` 变体均使用 Ubuntu 20.04 和 Python 3.11，提供 `luciole` 用户（UID/GID 1000）、公钥 SSH、zsh 和 Oh My Zsh、Vim 和 Neovim/NvChad、WSLg、GCC 和 LLVM、CMake/Ninja、Node.js/pnpm、uv、micromamba 以及预缓存的 pre-commit hooks。x86 开发环境包含 `libopencv-dev`、`opencv-contrib-python`、libdatachannel、rpclib 和 iceoryx。推理使用 CPU 版 ONNX Runtime 1.18.1。

两版均从 Ubuntu 20.04 仓库安装 x86_64 的 Boost 和 console_bridge 开发包（`libboost-all-dev` 和 `libconsole-bridge-dev`）。

两版还在 `/opt/opencv/4.9` 下提供 OpenCV 4.9.0 的 x86_64 动态库，供依赖 `libopencv_*.so.409` 的现有程序使用。构建包含 OpenCV 主仓库和 CPU 构建支持的 contrib C++ 模块，动态链接器通过 `ldconfig` 找到 `.409` 库。x86 CMake 默认仍查找 Ubuntu 的 OpenCV 4.2 包。若要显式用 OpenCV 4.9 编译，请在新构建目录配置 `-DOpenCV_DIR=/opt/opencv/4.9/lib/cmake/opencv4`。

| GHCR tag | 内容 | Compose 服务 | 主机 SSH 端口 |
| --- | --- | --- | --- |
| `cpu-ubuntu20.04` | CPU 开发工具及 ARM64 OpenCV、ONNX Runtime C++ SDK | `cpu` | `2224` |
| `cann8.5.0-310b-ubuntu20.04` | CPU 版，加上 CANN 8.5.0 x86 ATC、310B 算子和 ARM64 AscendCL 链接文件 | `cann` | `2225` |

## 构建与启动

在原生 amd64 Docker 主机上，使用[仓库构建命令](../../README_zh.md#2-校验构建与烟测)从同一检出构建并烟测两版。

```bash
image-kit build luciole-cross-dev
```

要构建某一版的本地标签，可以在本目录运行 Compose。CANN 服务以 CPU 服务的构建结果为基础。

```bash
mkdir -p mount configs
install -d -m 700 .ssh
(umask 077 && touch configs/zsh_history configs/bash_history)
docker compose build cpu
docker compose up -d cpu
docker compose exec cpu zsh

docker compose build cann
docker compose up -d cann
docker compose exec cann zsh
```

使用 Docker Compose 2.23.1 或更新版本。以下挂载需要对容器用户（UID 1000）可写，运行 `docker compose down` 后仍会保留。

- `./mount` 是工作区，`docker compose exec` 从容器内的 `/work` 开始。
- `./.ssh` 保存 SSH 配置。将公钥加入 `./.ssh/authorized_keys`，权限设为 `0600`。SSH 登录后位于 `/home/luciole`。
- `./configs/zsh_history` 和 `./configs/bash_history` 分别挂载到容器内的 `~/.zsh_history` 和 `~/.bash_history`。首次启动前先用上面的 `touch` 准备文件，避免 Compose 将缺失的源路径创建为目录。

使用代理时，在 `docker-compose.yml` 中填写默认留空的大小写代理变量。

`cpu` 和 `cann` 共用工作区、SSH 配置和两个历史文件。运行 `docker compose stop` 可停止服务。在 WSLg 上可运行 `docker compose -f docker-compose.yml -f docker-compose.wslg.yml up -d cpu`，也可选择 `cann` 服务。

如果直接用 Docker 构建，在仓库根目录依次执行下面两条命令。第二条以 CPU tag 为基础。

```bash
docker build --platform linux/amd64 -f src/luciole-cross-dev/Dockerfile \
  -t ghcr.io/dkuav/luciole-cross-dev:cpu-ubuntu20.04 .
docker build --platform linux/amd64 -f src/luciole-cross-dev/Dockerfile \
  --build-arg IMAGE_FLAVOR=cann \
  --build-arg BASE_IMAGE=ghcr.io/dkuav/luciole-cross-dev:cpu-ubuntu20.04 \
  -t ghcr.io/dkuav/luciole-cross-dev:cann8.5.0-310b-ubuntu20.04 .
```

## ARM64 交叉编译

```bash
cmake -S . -B build-arm64 -G Ninja \
  -DCMAKE_TOOLCHAIN_FILE=/opt/toolchains/aarch64-linux-gnu.cmake
cmake --build build-arm64
readelf -h build-arm64/your-app
```

`find_package(OpenCV CONFIG REQUIRED)` 会找到 `/opt/opencv/aarch64` 内置的 ARM64 OpenCV 4.2.0 C++ SDK。它面向无桌面环境的 CPU 图像处理，提供图像编解码、标定、DNN 等模块。ARM64 Python 绑定以及 GUI、FFmpeg、GStreamer 和 V4L 后端可由项目自己的 SDK 提供。x86 的 Python 和桌面 C++ OpenCV 各自安装。

ARM64 CPU 推理使用 `/opt/onnxruntime/aarch64/include` 和 `/opt/onnxruntime/aarch64/lib/libonnxruntime.so`。x86 C++ 使用对应的 `/opt/onnxruntime/x86_64`。部署时随应用分发对应的 ARM64 动态库，或在板端安装它们，并关闭指向构建容器路径的 RPATH。使用板端 SDK 时可显式指定 `CMAKE_SYSROOT` 和 `OpenCV_DIR`。最终在 `glibc` 和 `libstdc++` 兼容的目标板上运行验收。

AscendCL 应用使用 `cann` 版，包含 `/usr/local/Ascend/cann/include` 中的头文件和 `/usr/local/Ascend/cann/devlib/aarch64/libascendcl.so` 链接桩。部署时关闭指向构建容器路径的 RPATH，由板端 CANN Runtime 提供真正的库。 [CANN 交叉编译指南](https://www.hiascend.com/doc_center/source/zh/canncommercial/850/softwareinst/instg/instg_0055.html)

## 将 ONNX 转换为 310B 板卡的 OM

CANN 版的 `atc` 在 x86 CPU 上运行，使用独立 Python 环境。在 ONNX 模型所在目录执行以下命令。

```bash
# 将烟测 SoC 换成实际目标板卡的完整 SoC 型号。
SOC=Ascend310B4
atc --model=model.onnx --framework=5 --output=model-310b --soc_version="$SOC"
```

动态输入可提供输入形状或相应的 ATC 动态形状参数。生成的 OM 应配合与目标 SoC 兼容的 CANN Runtime、驱动与固件使用。 [ATC SoC 参数](https://www.hiascend.com/document/detail/en/canncommercial/850/devaids/atctool/atlasatcparam_16_0036.html)

两版必过烟测均覆盖 SSH、开发工具、x86_64 Boost 和 console_bridge、CPU OpenCV 和 ONNX Runtime、OpenCV `.409` 动态库加载，以及两套 ARM64 SDK 的交叉链接。CANN 版还实际生成 `Ascend310B4` OM 并交叉链接 ARM64 AscendCL。部署验收要在实际目标板运行 ARM64 应用和 OM。
