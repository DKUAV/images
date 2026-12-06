# Luciole TensorRT 开发镜像

[English](README.md)

基于 `nvidia/cuda:12.9.2-cudnn-devel-ubuntu20.04` 的 amd64 开发镜像。NVIDIA GPU 推理使用 TensorRT 10.13.0，CPU 推理使用 ONNX Runtime 1.18.1。镜像包含 CANN 8.5.0 x86 ATC 和昇腾 310B 算子包，省去 ROS 和 PyTorch。

开发用户为 `luciole`（UID 和 GID 均为 1000），提供 zsh、密钥 SSH、CMake/Ninja、GCC、LLVM、OpenCV、Python 3.11、pre-commit 和 Luciole 开发终端。TensorRT 提供 C++ 头文件、ONNX Parser、插件和 `trtexec`。Python 的 `onnxruntime` 使用 CPU 执行提供程序。x86 与 ARM64 的原生 SDK 分别位于 `/opt/onnxruntime/x86_64` 和 `/opt/onnxruntime/aarch64`。

## 构建和启动

在原生 amd64 Docker 宿主机上，从仓库根目录执行以下命令。

```bash
git submodule update --init --recursive
docker build --platform linux/amd64 -f src/luciole-tensorrt-dev/Dockerfile \
  -t ghcr.io/dkuav/luciole-tensorrt-dev:cuda12.9.2-ubuntu20.04 .
cd src/luciole-tensorrt-dev
mkdir -p mount configs
install -d -m 700 .ssh
(umask 077 && touch configs/zsh_history configs/bash_history)
docker compose up -d
docker compose exec app zsh
```

使用 Docker Compose 2.23.1 或更新版本。以下挂载需要对容器用户（UID 1000）可写，运行 `docker compose down` 后仍会保留。

- `./mount` 是工作区，`docker compose exec` 从容器内的 `/work` 开始。
- `./.ssh` 保存 SSH 配置。将公钥加入 `./.ssh/authorized_keys`，权限设为 `0600`。SSH 登录后位于 `/home/luciole`。
- `./configs/zsh_history` 和 `./configs/bash_history` 分别挂载到容器内的 `~/.zsh_history` 和 `~/.bash_history`。首次启动前先用上面的 `touch` 准备文件，避免 Compose 将缺失的源路径创建为目录。

使用代理时，在 `docker-compose.yml` 中填写默认留空的大小写代理变量。

Compose 启用 NVIDIA GPU，并将 SSH 映射到 `2223` 端口。运行 `docker compose stop` 可停止服务。在 WSLg 宿主机上，用 `docker compose -f docker-compose.yml -f docker-compose.wslg.yml up -d` 启用 GUI 转发。

## 把 ONNX 模型转换为昇腾 OM

`atc` 只在自身的进程环境中加载 CANN 8.5.0，编译器使用独立的 Python 依赖。转换在 x86 CPU 上执行。进入容器后，在 ONNX 模型所在目录运行以下命令。

```bash
# Ascend310B4 是烟测目标。部署时将 SOC 设置为板端的完整 SoC 型号。
SOC=Ascend310B4
atc --model=model.onnx --framework=5 --output=model-310b --soc_version="$SOC"
```

对于动态输入，可以用 `--input_shape` 固定输入形状，或配置合适的 ATC 动态形状参数。生成的 `.om` 面向所选 SoC，需在 CANN Runtime、驱动和固件配套的目标板上验证。 [ATC SoC 参数](https://www.hiascend.com/document/detail/en/canncommercial/850/devaids/atctool/atlasatcparam_16_0036.html)

## 交叉编译 ARM64 应用

```bash
cmake -S . -B build-arm64 -G Ninja \
  -DCMAKE_TOOLCHAIN_FILE=/opt/toolchains/aarch64-linux-gnu.cmake
cmake --build build-arm64
readelf -h build-arm64/your-app
```

按目标文件系统编译时，加上 `-DCMAKE_SYSROOT=/path/to/board-sysroot`。CPU 推理应用链接 ARM64 ONNX Runtime SDK，部署时携带对应运行库或在板上安装。AscendCL 应用使用 `/usr/local/Ascend/cann/include` 中的头文件，并链接 `/usr/local/Ascend/cann/devlib/aarch64` 中的 ARM64 `libascendcl.so` 链接桩。如果 CMake 传入了 SDK 库的绝对路径，部署时应去掉编译环境的 RPATH，由板端已安装的 CANN Runtime 提供真正的动态库。Jetson GPU 应用需要对应 JetPack 版本的 sysroot 和 CUDA/TensorRT SDK。 [CANN 交叉编译](https://www.hiascend.com/doc_center/source/zh/canncommercial/850/softwareinst/instg/instg_0055.html)

## 验证

按仓库的[原生构建和烟测流程](../../README_zh.md#本地构建与烟测)验证 `luciole-tensorrt-dev/cuda12.9.2-ubuntu20.04`。必过烟测验证 SSH 登录、ONNX Runtime Python 和 C++ 推理、TensorRT C++ SDK、用 CPU 生成 `Ascend310B4` 的 OM，以及 ARM64 应用的交叉链接。在 NVIDIA GPU 主机上，从仓库根目录执行下列命令，可额外验证 engine 构建、加载和 GPU 推理。

```bash
docker run --rm --gpus all -e SMOKE_HARD_GATE=1 -e TENSORRT_GPU_SMOKE=1 \
  -v "$PWD/src/_tests:/tmp/smoke:ro" \
  ghcr.io/dkuav/luciole-tensorrt-dev:cuda12.9.2-ubuntu20.04 \
  bash -c 'source /tmp/smoke/_lib.sh && source /tmp/smoke/smoke-tensorrt-dev.sh'
```

板端验收需要在配套的目标板上运行 ARM64 程序和 OM。
