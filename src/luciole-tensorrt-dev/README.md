# Luciole TensorRT development image

[中文版](README_zh.md)

An amd64 development image based on `nvidia/cuda:12.9.2-cudnn-devel-ubuntu20.04`. It provides TensorRT 10.13.0 for NVIDIA GPU inference, ONNX Runtime 1.18.1 for CPU inference, and CANN 8.5.0 x86 ATC with the Ascend 310B operator package. The image has no ROS or PyTorch dependency.

The developer account is `luciole` (UID and GID 1000), with zsh, key-only SSH, CMake/Ninja, GCC, LLVM, OpenCV, Python 3.11, pre-commit, and the Luciole developer shell. TensorRT's C++ headers, ONNX Parser, plugins and `trtexec` are installed. The Python `onnxruntime` package uses the CPU provider. The native SDK and the ARM64 SDK are available under `/opt/onnxruntime/x86_64` and `/opt/onnxruntime/aarch64`, respectively.

## Build and start

From the repository root on a native amd64 Docker host:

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

Use Docker Compose 2.23.1 or later. Give the container user (UID 1000) write access to the following host mounts. They persist after `docker compose down`.

- `./mount` is the workspace. `docker compose exec` starts in `/work`.
- `./.ssh` holds the SSH configuration. Add your public key to `./.ssh/authorized_keys` (mode `0600`). SSH sessions start in `/home/luciole`.
- `./configs/zsh_history` and `./configs/bash_history` are mounted at `~/.zsh_history` and `~/.bash_history` in the container. Run the `touch` command above before the first start so Compose does not create directories at missing file paths.

To use a proxy, fill in the empty upper- and lowercase proxy values in `docker-compose.yml`.

Compose requests NVIDIA GPU access and maps SSH to port `2223`. Use `docker compose stop` to stop the service. On a WSLg host, start it with `docker compose -f docker-compose.yml -f docker-compose.wslg.yml up -d` to enable GUI forwarding.

## Convert an ONNX model to Ascend OM

The `atc` command loads the CANN 8.5.0 environment in its own process. This keeps the compiler's Python dependencies out of the interactive development environment. Model conversion works on the x86 CPU. Run the following in the container from the directory containing the ONNX model:

```bash
# Ascend310B4 is the smoke-test target. Set SOC to the complete board SoC.
SOC=Ascend310B4
atc --model=model.onnx --framework=5 --output=model-310b --soc_version="$SOC"
```

For a model with dynamic inputs, provide the intended shape using `--input_shape` or the appropriate ATC dynamic-shape options. The `.om` is intended for the selected SoC and a compatible board-side CANN Runtime, driver and firmware. Validate it on the board. [ATC SoC selection](https://www.hiascend.com/document/detail/en/canncommercial/850/devaids/atctool/atlasatcparam_16_0036.html)

## Cross-compile ARM64 applications

```bash
cmake -S . -B build-arm64 -G Ninja \
  -DCMAKE_TOOLCHAIN_FILE=/opt/toolchains/aarch64-linux-gnu.cmake
cmake --build build-arm64
readelf -h build-arm64/your-app
```

Add `-DCMAKE_SYSROOT=/path/to/board-sysroot` when building against the target filesystem. Link CPU inference against the ARM64 ONNX Runtime SDK and package its ARM64 runtime with the application or install it on the target. For an AscendCL application, add `/usr/local/Ascend/cann/include` to the include path and link the ARM64 stub `libascendcl.so` under `/usr/local/Ascend/cann/devlib/aarch64`. Tell CMake to omit build RPATHs from deployed binaries if using explicit SDK library paths. The target resolves real AscendCL libraries from its installed CANN Runtime. Jetson GPU applications require the sysroot and CUDA/TensorRT SDK for their JetPack release. [CANN cross-compilation](https://www.hiascend.com/doc_center/source/en/canncommercial/850/softwareinst/instg/instg_0055.html)

## Verify

Use the repository's [native build and smoke workflow](../../README.md#local-build-and-smoke-tests) for `luciole-tensorrt-dev/cuda12.9.2-ubuntu20.04`. The required smoke test checks SSH login, runs CPU inference with both ONNX Runtime APIs, checks the TensorRT C++ SDK, compiles an `Ascend310B4` OM on the CPU, and checks the linked ARM64 binaries. To also build, reload and run an engine on an NVIDIA GPU, run from the repository root:

```bash
docker run --rm --gpus all -e SMOKE_HARD_GATE=1 -e TENSORRT_GPU_SMOKE=1 \
  -v "$PWD/src/_tests:/tmp/smoke:ro" \
  ghcr.io/dkuav/luciole-tensorrt-dev:cuda12.9.2-ubuntu20.04 \
  bash -c 'source /tmp/smoke/_lib.sh && source /tmp/smoke/smoke-tensorrt-dev.sh'
```

Board acceptance runs the ARM64 application and the OM on the configured board.
