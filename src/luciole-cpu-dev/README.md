# Luciole CPU Development Image

[中文](README_zh.md)

This `linux/amd64` image uses Ubuntu 20.04 and Python 3.11. It carries the Luciole development environment with the `luciole` user (UID/GID 1000), key-only SSH, zsh and Oh My Zsh, Vim and Neovim/NvChad, WSLg, GCC and LLVM, CMake/Ninja, Node.js/pnpm, uv, micromamba, and cached pre-commit hooks. The native toolset includes `libopencv-dev`, `opencv-contrib-python`, libdatachannel, rpclib, and iceoryx. Inference uses CPU ONNX Runtime 1.18.1.

## Build and start

On a native amd64 Docker host, run from the repository root.

```bash
git submodule update --init --recursive
docker build --platform linux/amd64 -f src/luciole-cpu-dev/Dockerfile \
  -t ghcr.io/dkuav/luciole-cpu-dev:ubuntu20.04 .
cd src/luciole-cpu-dev
docker compose up -d
docker compose exec app zsh
```

SSH listens on host port `2224`. Add your public key to `/home/luciole/.ssh/authorized_keys` in the running container before connecting. `docker compose stop` stops the container. `docker compose down` also discards its writable filesystem. For GUI forwarding on WSLg, run `docker compose -f docker-compose.yml -f docker-compose.wslg.yml up -d`.

## Cross-compile for ARM64

```bash
cmake -S . -B build-arm64 -G Ninja \
  -DCMAKE_TOOLCHAIN_FILE=/opt/toolchains/aarch64-linux-gnu.cmake
cmake --build build-arm64
readelf -h build-arm64/your-app
```

`find_package(OpenCV CONFIG REQUIRED)` finds the bundled OpenCV 4.2.0 ARM64 C++ SDK under `/opt/opencv/aarch64`. It provides CPU image processing, codecs, calibration, DNN, and other computer vision modules for headless applications. ARM64 Python bindings and GUI, FFmpeg, GStreamer, and V4L backends can come from a project's own SDK. The x86 Python and desktop C++ OpenCV packages are installed independently.

For CPU inference, include `/opt/onnxruntime/aarch64/include` and link `/opt/onnxruntime/aarch64/lib/libonnxruntime.so`. Use the corresponding `/opt/onnxruntime/x86_64` paths for native C++. Ship the matching ARM64 shared libraries with the application or install them on the board. Disable the build-container RPATH for deployment. Set `CMAKE_SYSROOT` and `OpenCV_DIR` explicitly when compiling against a board SDK. Deploy on a board with compatible `glibc` and `libstdc++` and test the resulting binary there.

The [required native smoke](../../README.md#2-validate-build-and-test-an-image) verifies public-key SSH, developer tools, native Python and C++ inference and OpenCV, and CMake cross-linking of both ARM64 SDKs.
