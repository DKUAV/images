# Luciole Cross-Compilation Development Image

[中文](README_zh.md)

Both `linux/amd64` variants use Ubuntu 20.04 and Python 3.11. The `luciole` user (UID/GID 1000) has key-only SSH, zsh and Oh My Zsh, Vim and Neovim/NvChad, WSLg, GCC and LLVM, CMake/Ninja, Node.js/pnpm, uv, micromamba, and cached pre-commit hooks. The native toolset includes `libopencv-dev`, `opencv-contrib-python`, libdatachannel, rpclib, and iceoryx. Inference uses CPU ONNX Runtime 1.18.1.

Both variants install the native Boost and console_bridge development packages (`libboost-all-dev` and `libconsole-bridge-dev`) from the Ubuntu 20.04 repositories.

Both variants default to OpenCV 4.9.0 for C++ development. On x86_64, CMake `find_package(OpenCV)` and `pkg-config opencv4` select the SDK under `/opt/opencv/4.9`. The SDK includes the contrib C++ modules supported by the CPU build, and the dynamic linker discovers its `libopencv_*.so.409` libraries through `ldconfig`. Ubuntu's `libopencv-dev` 4.2 package is still installed. Use a fresh CMake build directory when migrating an existing build so it picks up the new default.

| GHCR tag | Contents | Compose service | Host SSH port |
| --- | --- | --- | --- |
| `cpu-ubuntu20.04` | CPU development tools and ARM64 OpenCV, ONNX Runtime, and GoogleTest C++ SDKs | `cpu` | `2224` |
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

Both variants provide five CMake profiles and four ARM64 sysroots. Select a file under `/opt/cross/targets/` and use a separate build directory for each profile.

| Target | glibc | GCC | Toolchain file |
| --- | --- | --- | --- |
| Ubuntu 18.04 | 2.27 | 7.5 | `ubuntu18.04-aarch64-gcc7.cmake` |
| Ubuntu 18.04 | 2.27 | 8.4 | `ubuntu18.04-aarch64-gcc8.cmake` |
| Ubuntu 20.04 | 2.31 | 9 | `ubuntu20.04-aarch64-gcc9.cmake` |
| Ubuntu 22.04 | 2.35 | 11.3.1 | `ubuntu22.04-aarch64-gcc11.cmake` |
| openEuler 22.03 LTS SP4 | 2.34 | 10.3.1 | `openeuler22.03-aarch64-gcc10.cmake` |

```bash
target=ubuntu22.04-aarch64-gcc11
cmake -S . -B "build-$target" -G Ninja \
  -DCMAKE_TOOLCHAIN_FILE="/opt/cross/targets/$target.cmake"
cmake --build "build-$target"
```

Compilers live under `/opt/cross/toolchains/` and target files under `/opt/cross/sysroots/`. Ubuntu 20.04 links to the installed cross packages and SDKs. Ubuntu 22.04 and openEuler use Arm GNU compilers with their respective ARM64 distribution packages. Each has a separate build of OpenCV 4.9.0 and GoogleTest 1.10.0. Request C++17 explicitly for projects that need it.

The original Ubuntu 20.04 entry point retains its package search paths and leaves `CMAKE_SYSROOT` unset by default.

```bash
cmake -S . -B build-arm64 -G Ninja \
  -DCMAKE_TOOLCHAIN_FILE=/opt/toolchains/aarch64-linux-gnu.cmake
cmake --build build-arm64
readelf -h build-arm64/your-app
```

`find_package(OpenCV CONFIG REQUIRED)` finds the bundled OpenCV 4.9.0 ARM64 C++ SDK under `/opt/opencv/aarch64`. It provides CPU image processing, codecs, calibration, DNN, and other computer vision modules for headless applications. ARM64 Python bindings and GUI, FFmpeg, GStreamer, and V4L backends can come from a project's own SDK. The x86 Python and desktop C++ OpenCV packages are installed independently.

With the ARM64 toolchain above, `find_package(GTest CONFIG REQUIRED)` finds GoogleTest 1.10.0 under `/opt/gtest/aarch64`. Link ARM64 test executables to `GTest::gtest_main` and run them on the target board. For a custom toolchain, pass `-DGTest_DIR=/opt/gtest/aarch64/lib/cmake/GTest`. Native development uses Ubuntu's x86_64 `libgtest-dev` and `libgmock-dev` packages.

For CPU inference, include `/opt/onnxruntime/aarch64/include` and link `/opt/onnxruntime/aarch64/lib/libonnxruntime.so`. Use the corresponding `/opt/onnxruntime/x86_64` paths for native C++. Ship the matching ARM64 shared libraries with the application or install them on the board. Disable the build-container RPATH for deployment. Set `CMAKE_SYSROOT` and `OpenCV_DIR` explicitly when compiling against a board SDK. Deploy on a board with compatible `glibc` and `libstdc++` and test the resulting binary there.

For AscendCL, use the `cann` variant. Include `/usr/local/Ascend/cann/include` and link the stub at `/usr/local/Ascend/cann/devlib/aarch64/libascendcl.so`. Disable the build-container RPATH for deployment and resolve the real library from the board's runtime. [CANN cross-compilation guide](https://www.hiascend.com/doc_center/source/en/canncommercial/850/softwareinst/instg/instg_0055.html)

## Cross-compile for Ubuntu 18.04 ARM64

Both variants include a Bionic SDK assembled from Ubuntu packages. GCC and G++ 8.4 and 7.5 each have their own toolchain directory with binutils. They share the ARM64 glibc 2.27 sysroot, which contains OpenCV 4.9.0 and GoogleTest 1.10.0 built with GCC 8.4. Select a toolchain when configuring a fresh build directory.

```bash
cmake -S . -B build-bionic -G Ninja \
  -DCMAKE_TOOLCHAIN_FILE=/opt/cross/targets/ubuntu18.04-aarch64-gcc8.cmake
cmake --build build-bionic
```

Use `ubuntu18.04-aarch64-gcc8.cmake` for GCC 8.4 and projects using C++17 `std::filesystem`, such as `tensor_infer`. Link `stdc++fs` with GCC 8 if the project does not already do so. For a project requiring GCC 7.5, set `CMAKE_TOOLCHAIN_FILE=/opt/cross/targets/ubuntu18.04-aarch64-gcc7.cmake` in a separate build directory. Both target files select the compiler, set `CMAKE_SYSROOT`, and locate the SDK packages. For CPU inference on Bionic, choose an ONNX Runtime build whose ARM64 dependencies match the target system.

The packaged sysroot contains Bionic ARM64 runtime and development files in their package paths. For a board-specific sysroot, use the board's root filesystem and matching development SDK, keep installed paths, and pass the resulting directory as `CMAKE_SYSROOT`. Identify additional sysroots by board OS version and architecture, and include the vendor SDK version when it affects compatibility.

The following paths show the Ubuntu 18.04 subset.

```text
/opt/cross/
├── toolchains/                       # Cross-compilers that run on the build host
│   ├── aarch64-linux-gnu -> aarch64-linux-gnu-gcc8
│   ├── aarch64-linux-gnu-gcc8/        # Bionic GCC and G++ 8.4, binutils, support files
│   └── aarch64-linux-gnu-gcc7/        # Bionic GCC and G++ 7.5, binutils, support files
├── targets/                          # CMake toolchain files selected at configure time
│   ├── ubuntu18.04-aarch64-gcc8.cmake
│   ├── ascend310b4.cmake -> ubuntu18.04-aarch64-gcc8.cmake
│   ├── ubuntu18.04-aarch64-gcc7.cmake # GCC 7.5 for Ubuntu 18.04 ARM64
│   └── bionic-aarch64.cmake           # Shared sysroot and package search settings
└── sysroots/                         # Target filesystems used for compiling and linking
    └── ubuntu18.04-aarch64/          # Sysroot matching the Ubuntu 18.04 ARM64 board
        ├── lib/                      # Board layout for the loader and system libraries
        ├── usr/                      # System files and local installations
        │   ├── include/              # System headers
        │   ├── lib/                  # System libraries and linker inputs
        │   └── local/Ascend/cann/    # Included in the CANN variant
        │       ├── include/          # AscendCL headers
        │       └── devlib/aarch64/   # ARM64 AscendCL linker stub
        └── opt/                      # Additional SDK dependencies at their install paths
            └── third_party/          # Example prefix for SDK-built dependencies
                ├── opencv/           # Headers, libraries, and CMake package files
                └── googletest/       # Headers, static libraries, and CMake files for tests
```

Only the CANN variant installs CANN. All four sysroots link to the same AscendCL headers and ARM64 stub under `/usr/local/Ascend/cann`. For a project that takes explicit AscendCL paths, use the sysroot's `include/` and `devlib/aarch64/libascendcl.so` under that prefix. Run the application with the CANN runtime installed on the board. [CANN installation guide](https://www.hiascend.com/doc_center/source/zh/canncommercial/850/softwareinst/instg/instg_0008.html)

OpenCV and GoogleTest use the prefix of the selected target package. Preserve the distribution package layout when it supplies the dependency. For dependencies built for the SDK, choose an install prefix inside the sysroot, such as `/usr/local` or the per-package paths under `/opt/third_party` shown above. Configure the target CMake file to find the packages at their actual install locations.

For internal SDKs, build a derived image from a digest-pinned public image. Keep the vendor's x86_64 tools at their original container path, such as `/opt/<vendor>`. The same path under a sysroot resolves to `/opt/cross/sysroots/<board-os-version>-aarch64/opt/<vendor>` in the container. Point the target CMake file at the ARM64 package paths explicitly when the vendor's configuration uses absolute paths. If two vendor installers require the same container path, use a separate derived image for each.

## Convert an ONNX model for a 310B board

The CANN variant runs `atc` on the x86 CPU with a dedicated Python environment. Run the following from a directory containing your model.

```bash
# Replace the smoke-test SoC with the exact SoC of the target board.
SOC=Ascend310B4
atc --model=model.onnx --framework=5 --output=model-310b --soc_version="$SOC"
```

For models with dynamic inputs, provide the input shape or the applicable ATC dynamic-shape options. Deploy the OM with the CANN runtime, driver and firmware compatible with the selected SoC. [ATC SoC options](https://www.hiascend.com/document/detail/en/canncommercial/850/devaids/atctool/atlasatcparam_16_0036.html)

Both variants require smoke tests for SSH, developer tools, native libraries and CPU inference, and the Focal ARM64 SDK. Ubuntu 22.04 and openEuler tests check the OpenCV, GoogleTest and system library paths. The Bionic smoke cross-links OpenCV and GoogleTest with GCC 8.4 and OpenCV with GCC 7.5, checking the linked glibc path and ELF requirements for glibc and libstdc++. The CANN variant also requires ATC conversion for `Ascend310B4` and AscendCL linking with all five toolchains. Run the ARM64 application and OM on the target board for deployment acceptance.
