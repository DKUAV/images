# Luciole CPU 开发镜像

[English](README.md)

这个 `linux/amd64` 镜像使用 Ubuntu 20.04 和 Python 3.11，提供 `luciole` 用户（UID/GID 1000）、公钥 SSH、zsh 和 Oh My Zsh、Vim 和 Neovim/NvChad、WSLg、GCC 和 LLVM、CMake/Ninja、Node.js/pnpm、uv、micromamba 以及预缓存的 pre-commit hooks。x86 开发环境包含 `libopencv-dev`、`opencv-contrib-python`、libdatachannel、rpclib 和 iceoryx。推理使用 CPU 版 ONNX Runtime 1.18.1。

## 构建与启动

在原生 amd64 Docker 主机上，从仓库根目录执行以下命令。

```bash
git submodule update --init --recursive
docker build --platform linux/amd64 -f src/luciole-cpu-dev/Dockerfile \
  -t ghcr.io/dkuav/luciole-cpu-dev:ubuntu20.04 .
cd src/luciole-cpu-dev
docker compose up -d
docker compose exec app zsh
```

SSH 映射到主机的 `2224` 端口。连接前将公钥添加到运行中容器的 `/home/luciole/.ssh/authorized_keys`。`docker compose stop` 停止容器，`docker compose down` 还会移除容器的可写文件系统。在 WSLg 上可运行 `docker compose -f docker-compose.yml -f docker-compose.wslg.yml up -d` 启用 GUI 转发。

## ARM64 交叉编译

```bash
cmake -S . -B build-arm64 -G Ninja \
  -DCMAKE_TOOLCHAIN_FILE=/opt/toolchains/aarch64-linux-gnu.cmake
cmake --build build-arm64
readelf -h build-arm64/your-app
```

`find_package(OpenCV CONFIG REQUIRED)` 会找到 `/opt/opencv/aarch64` 内置的 ARM64 OpenCV 4.2.0 C++ SDK。它面向无桌面环境的 CPU 图像处理，提供图像编解码、标定、DNN 等模块。ARM64 Python 绑定以及 GUI、FFmpeg、GStreamer 和 V4L 后端可由项目自己的 SDK 提供。x86 的 Python 和桌面 C++ OpenCV 各自安装。

ARM64 CPU 推理使用 `/opt/onnxruntime/aarch64/include` 和 `/opt/onnxruntime/aarch64/lib/libonnxruntime.so`。x86 C++ 使用对应的 `/opt/onnxruntime/x86_64`。部署时随应用分发对应的 ARM64 动态库，或在板端安装它们，并关闭指向构建容器路径的 RPATH。需要使用板端 SDK 时可显式指定 `CMAKE_SYSROOT` 和 `OpenCV_DIR`。最终在 `glibc` 和 `libstdc++` 兼容的目标板上运行验收。

[必过烟测](../../README_zh.md#2-校验构建与烟测)覆盖公钥 SSH、开发工具、x86 Python/C++ 推理和 OpenCV，以及通过 CMake 链接两套 ARM64 SDK。
