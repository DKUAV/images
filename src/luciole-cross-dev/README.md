# Luciole Cross-Compilation Development Image

[中文](README_zh.md)

Both `linux/amd64` variants use Ubuntu 20.04 and Python 3.11. The `luciole` user (UID/GID 1000) has key-only SSH, zsh and Oh My Zsh, Vim and Neovim/NvChad, WSLg, GCC and LLVM, CMake/Ninja, Node.js/pnpm, uv, micromamba, and cached pre-commit hooks. The native toolset includes `libopencv-dev`, `opencv-contrib-python`, libdatachannel, rpclib, and iceoryx. Inference uses CPU ONNX Runtime 1.18.1.

Both variants install the native Boost and console_bridge development packages (`libboost-all-dev` and `libconsole-bridge-dev`) from the Ubuntu 20.04 repositories.

Both variants also provide OpenCV 4.9.0 x86_64 shared libraries under `/opt/opencv/4.9` for existing applications that require `libopencv_*.so.409`. The build includes OpenCV and the contrib C++ modules supported by the CPU build. The dynamic linker discovers the `.409` libraries through `ldconfig`. Native CMake searches still default to the Ubuntu OpenCV 4.2 package. To explicitly build against OpenCV 4.9, configure a fresh build directory with `-DOpenCV_DIR=/opt/opencv/4.9/lib/cmake/opencv4`.

| GHCR tag | Contents | Compose service | Host SSH port |
| --- | --- | --- | --- |
| `cpu-ubuntu20.04` | CPU development tools and ARM64 OpenCV and ONNX Runtime C++ SDKs | `cpu` | `2224` |
| `cann8.5.0-310b-ubuntu20.04` | CPU variant plus CANN 8.5.0 x86 ATC, 310B operators, and ARM64 AscendCL linker inputs | `cann` | `2225` |

## Build and start

Use the [repository build command](../../README.md#2-validate-build-and-test-an-image) on a native amd64 Docker host to build and test both variants from one checkout.

```bash
image-kit build luciole-cross-dev
```

To build a single local channel, run Compose from this directory. The CANN service uses the CPU service as its build context.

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

Use Docker Compose 2.23.1 or later. Give the container user (UID 1000) write access to the following host mounts. They persist after `docker compose down`.

- `./mount` is the workspace. `docker compose exec` starts in `/work`.
- `./.ssh` holds the SSH configuration. Add your public key to `./.ssh/authorized_keys` (mode `0600`). SSH sessions start in `/home/luciole`.
- `./configs/zsh_history` and `./configs/bash_history` are mounted at `~/.zsh_history` and `~/.bash_history` in the container. Run the `touch` command above before the first start so Compose does not create directories at missing file paths.

To use a proxy, fill in the empty upper- and lowercase proxy values in `docker-compose.yml`.

The `cpu` and `cann` services share the workspace, SSH configuration and both history files. Use `docker compose stop` to stop the service. For GUI forwarding on WSLg, use `docker compose -f docker-compose.yml -f docker-compose.wslg.yml up -d cpu` or select the `cann` service.

For direct Docker builds, run both commands from the repository root. The second command uses the CPU tag as its base.

```bash
docker build --platform linux/amd64 -f src/luciole-cross-dev/Dockerfile \
  -t ghcr.io/dkuav/luciole-cross-dev:cpu-ubuntu20.04 .
docker build --platform linux/amd64 -f src/luciole-cross-dev/Dockerfile \
  --build-arg IMAGE_FLAVOR=cann \
  --build-arg BASE_IMAGE=ghcr.io/dkuav/luciole-cross-dev:cpu-ubuntu20.04 \
  -t ghcr.io/dkuav/luciole-cross-dev:cann8.5.0-310b-ubuntu20.04 .
```

## Cross-compile for ARM64

```bash
cmake -S . -B build-arm64 -G Ninja \
  -DCMAKE_TOOLCHAIN_FILE=/opt/toolchains/aarch64-linux-gnu.cmake
cmake --build build-arm64
readelf -h build-arm64/your-app
```

`find_package(OpenCV CONFIG REQUIRED)` finds the bundled OpenCV 4.2.0 ARM64 C++ SDK under `/opt/opencv/aarch64`. It provides CPU image processing, codecs, calibration, DNN, and other computer vision modules for headless applications. ARM64 Python bindings and GUI, FFmpeg, GStreamer, and V4L backends can come from a project's own SDK. The x86 Python and desktop C++ OpenCV packages are installed independently.

For CPU inference, include `/opt/onnxruntime/aarch64/include` and link `/opt/onnxruntime/aarch64/lib/libonnxruntime.so`. Use the corresponding `/opt/onnxruntime/x86_64` paths for native C++. Ship the matching ARM64 shared libraries with the application or install them on the board. Disable the build-container RPATH for deployment. Set `CMAKE_SYSROOT` and `OpenCV_DIR` explicitly when compiling against a board SDK. Deploy on a board with compatible `glibc` and `libstdc++` and test the resulting binary there.

For AscendCL, use the `cann` variant. Include `/usr/local/Ascend/cann/include` and link the stub at `/usr/local/Ascend/cann/devlib/aarch64/libascendcl.so`. Disable the build-container RPATH for deployment and resolve the real library from the board's runtime. [CANN cross-compilation guide](https://www.hiascend.com/doc_center/source/en/canncommercial/850/softwareinst/instg/instg_0055.html)

## Convert an ONNX model for a 310B board

The CANN variant runs `atc` on the x86 CPU with a dedicated Python environment. Run the following from a directory containing your model.

```bash
# Replace the smoke-test SoC with the exact SoC of the target board.
SOC=Ascend310B4
atc --model=model.onnx --framework=5 --output=model-310b --soc_version="$SOC"
```

For models with dynamic inputs, provide the input shape or the applicable ATC dynamic-shape options. Deploy the OM with the CANN runtime, driver and firmware compatible with the selected SoC. [ATC SoC options](https://www.hiascend.com/document/detail/en/canncommercial/850/devaids/atctool/atlasatcparam_16_0036.html)

Both variants require smoke tests for SSH, developer tools, native Boost and console_bridge, CPU OpenCV and ONNX Runtime, loading the OpenCV `.409` libraries, and ARM64 SDK linking. The CANN variant also requires ATC conversion for `Ascend310B4` and ARM64 AscendCL linking. Run the ARM64 application and OM on the target board for deployment acceptance.
