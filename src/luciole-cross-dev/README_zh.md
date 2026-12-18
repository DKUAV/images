# Luciole 交叉编译开发镜像

[English](README.md)

两个 `linux/amd64` 变体均使用 Ubuntu 20.04 和 Python 3.11，提供 `luciole` 用户（UID/GID 1000）、公钥 SSH、zsh 和 Oh My Zsh、Vim 和 Neovim/NvChad、WSLg、GCC 和 LLVM、CMake/Ninja、Node.js/pnpm、uv、micromamba 以及预缓存的 pre-commit hooks。x86 开发环境包含 `libopencv-dev`、`opencv-contrib-python`、libdatachannel、rpclib 和 iceoryx。推理使用 CPU 版 ONNX Runtime 1.18.1。

两版均从 Ubuntu 20.04 仓库安装 x86_64 的 Boost 和 console_bridge 开发包（`libboost-all-dev` 和 `libconsole-bridge-dev`）。

两版的 C++ 开发环境默认使用 OpenCV 4.9.0。x86_64 上的 CMake `find_package(OpenCV)` 和 `pkg-config opencv4` 会找到 `/opt/opencv/4.9` 下的 SDK，其中包含 CPU 构建支持的 contrib C++ 模块。动态链接器通过 `ldconfig` 找到 `libopencv_*.so.409`。Ubuntu 的 `libopencv-dev` 4.2 软件包仍随镜像安装。已有项目迁移时，请用新的 CMake 构建目录，让 CMake 重新查找默认版本。

| GHCR tag | 内容 | Compose 服务 | 主机 SSH 端口 |
| --- | --- | --- | --- |
| `cpu-ubuntu20.04` | CPU 开发工具及 ARM64 OpenCV、ONNX Runtime 和 GoogleTest C++ SDK | `cpu` | `2224` |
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

两版均提供五个 CMake 入口和四套 ARM64 sysroot。下表文件均位于 `/opt/cross/targets/`。每次切换目标时请使用新构建目录。

| 目标系统 | glibc | GCC | 工具链文件 |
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

`/opt/cross/toolchains/` 存放编译器，`/opt/cross/sysroots/` 按系统版本和架构组织。Ubuntu 20.04 通过符号链接复用已安装的交叉编译包和 SDK。Ubuntu 22.04 和 openEuler 使用 Arm GNU 编译器和各自发行版的 ARM64 开发包，分别编译 OpenCV 4.9.0 和 GoogleTest 1.10.0。C++17 项目应显式设置语言标准。

原有 Ubuntu 20.04 入口保留原来的包搜索路径，默认不设置 `CMAKE_SYSROOT`。

```bash
cmake -S . -B build-arm64 -G Ninja \
  -DCMAKE_TOOLCHAIN_FILE=/opt/toolchains/aarch64-linux-gnu.cmake
cmake --build build-arm64
readelf -h build-arm64/your-app
```

`find_package(OpenCV CONFIG REQUIRED)` 会找到 `/opt/opencv/aarch64` 内置的 ARM64 OpenCV 4.9.0 C++ SDK。它面向无桌面环境的 CPU 图像处理，提供图像编解码、标定、DNN 等模块。ARM64 Python 绑定以及 GUI、FFmpeg、GStreamer 和 V4L 后端可由项目自己的 SDK 提供。x86 的 Python 和桌面 C++ OpenCV 各自安装。

使用上述 ARM64 工具链时，`find_package(GTest CONFIG REQUIRED)` 会找到 `/opt/gtest/aarch64` 内置的 GoogleTest 1.10.0。将 ARM64 测试程序链接到 `GTest::gtest_main`，然后在目标板运行。使用自定义工具链时，可传入 `-DGTest_DIR=/opt/gtest/aarch64/lib/cmake/GTest`。原生开发使用 Ubuntu 的 x86_64 `libgtest-dev` 和 `libgmock-dev` 包。

ARM64 CPU 推理使用 `/opt/onnxruntime/aarch64/include` 和 `/opt/onnxruntime/aarch64/lib/libonnxruntime.so`。x86 C++ 使用对应的 `/opt/onnxruntime/x86_64`。部署时随应用分发对应的 ARM64 动态库，或在板端安装它们，并关闭指向构建容器路径的 RPATH。使用板端 SDK 时可显式指定 `CMAKE_SYSROOT` 和 `OpenCV_DIR`。最终在 `glibc` 和 `libstdc++` 兼容的目标板上运行验收。

AscendCL 应用使用 `cann` 版，包含 `/usr/local/Ascend/cann/include` 中的头文件和 `/usr/local/Ascend/cann/devlib/aarch64/libascendcl.so` 链接桩。部署时关闭指向构建容器路径的 RPATH，由板端 CANN Runtime 提供真正的库。 [CANN 交叉编译指南](https://www.hiascend.com/doc_center/source/zh/canncommercial/850/softwareinst/instg/instg_0055.html)

## Ubuntu 18.04 ARM64 交叉编译

两版均提供从 Ubuntu 软件包组装的 Bionic SDK。GCC 和 G++ 8.4、7.5 各有独立的工具链目录和 binutils，共用 ARM64 glibc 2.27 sysroot。sysroot 内的 OpenCV 4.9.0 和 GoogleTest 1.10.0 用 GCC 8.4 构建。在新建的构建目录中选择工具链。

```bash
cmake -S . -B build-bionic -G Ninja \
  -DCMAKE_TOOLCHAIN_FILE=/opt/cross/targets/ubuntu18.04-aarch64-gcc8.cmake
cmake --build build-bionic
```

`ubuntu18.04-aarch64-gcc8.cmake` 选择 GCC 8.4，适用于 `tensor_infer` 等使用 C++17 `std::filesystem` 的项目。用 GCC 8 时，项目需要链接 `stdc++fs`。需要 GCC 7.5 的项目可在独立构建目录中指定 `CMAKE_TOOLCHAIN_FILE=/opt/cross/targets/ubuntu18.04-aarch64-gcc7.cmake`。两份目标文件都会选择编译器、设置 `CMAKE_SYSROOT` 并查找 SDK 内的包。面向 Bionic 的 CPU 推理应使用 ARM64 运行依赖与板端匹配的 ONNX Runtime。

内置 sysroot 按软件包的路径放置 Bionic ARM64 运行库和开发文件。需要板卡专用 sysroot 时，使用该板的根文件系统和配套开发 SDK，保留实际安装路径，并将组装后的目录传给 `CMAKE_SYSROOT`。新增 sysroot 时用板端操作系统版本和架构命名，厂商 SDK 版本影响兼容性时也纳入标识。

以下为 Ubuntu 18.04 的目录节选。

```text
/opt/cross/
├── toolchains/                       # 在构建机上运行的交叉编译工具
│   ├── aarch64-linux-gnu -> aarch64-linux-gnu-gcc8
│   ├── aarch64-linux-gnu-gcc8/        # Bionic 的 GCC、G++ 8.4、binutils 及配套文件
│   └── aarch64-linux-gnu-gcc7/        # Bionic 的 GCC、G++ 7.5、binutils 及配套文件
├── targets/                          # CMake 配置时选用的工具链文件
│   ├── ubuntu18.04-aarch64-gcc8.cmake
│   ├── ascend310b4.cmake -> ubuntu18.04-aarch64-gcc8.cmake
│   ├── ubuntu18.04-aarch64-gcc7.cmake # Ubuntu 18.04 ARM64 使用 GCC 7.5
│   └── bionic-aarch64.cmake           # 共用的 sysroot 和依赖搜索设置
└── sysroots/                         # 编译和链接使用的目标根文件系统
    └── ubuntu18.04-aarch64/          # 与 Ubuntu 18.04 ARM64 板端匹配的 sysroot
        ├── lib/                      # 按板端布局放置动态加载器和系统库
        ├── usr/                      # 系统文件和本地安装的软件
        │   ├── include/              # 系统头文件
        │   ├── lib/                  # 系统库和链接所需文件
        │   └── local/Ascend/cann/    # CANN 变体提供
        │       ├── include/          # AscendCL 头文件
        │       └── devlib/aarch64/   # ARM64 AscendCL 链接桩
        └── opt/                      # 按安装路径放置 SDK 附加依赖
            └── third_party/          # SDK 自建依赖的示例前缀
                ├── opencv/           # 头文件、库和 CMake 包配置
                └── googletest/       # 单测用头文件、静态库和 CMake 包配置
```

仅 CANN 版安装一套 CANN。四套 sysroot 都通过符号链接共用 AscendCL 头文件和 ARM64 链接桩，入口位于各自的 `/usr/local/Ascend/cann`。项目需要显式指定 AscendCL 路径时，使用 sysroot 在该前缀下的 `include/` 和 `devlib/aarch64/libascendcl.so`。上板运行使用板端安装的 CANN Runtime。[CANN 安装指南](https://www.hiascend.com/doc_center/source/zh/canncommercial/850/softwareinst/instg/instg_0008.html)

OpenCV 和 GoogleTest 的位置取决于所用目标包。依赖由发行版提供时，保留其原安装路径。为 SDK 自行编译的依赖可以安装到 sysroot 内的 `/usr/local`，也可以像上图一样在 `/opt/third_party` 下为每个包指定前缀。目标 CMake 文件按实际安装位置查找这些包。

内网 SDK 通过派生镜像安装，基础镜像用 digest 固定。厂商的 x86_64 工具沿用容器内的原安装路径，例如 `/opt/<vendor>`。sysroot 下的同名路径在容器内对应 `/opt/cross/sysroots/<board-os-version>-aarch64/opt/<vendor>`。厂商配置使用绝对路径时，在目标 CMake 文件中显式指定 ARM64 包路径。若两套安装器要求占用同一个容器路径，可以各用一个派生镜像。

## 将 ONNX 转换为 310B 板卡的 OM

CANN 版的 `atc` 在 x86 CPU 上运行，使用独立 Python 环境。在 ONNX 模型所在目录执行以下命令。

```bash
# 将烟测 SoC 换成实际目标板卡的完整 SoC 型号。
SOC=Ascend310B4
atc --model=model.onnx --framework=5 --output=model-310b --soc_version="$SOC"
```

动态输入可提供输入形状或相应的 ATC 动态形状参数。生成的 OM 应配合与目标 SoC 兼容的 CANN Runtime、驱动与固件使用。 [ATC SoC 参数](https://www.hiascend.com/document/detail/en/canncommercial/850/devaids/atctool/atlasatcparam_16_0036.html)

两版必过烟测均覆盖 SSH、开发工具、原生库及 CPU 推理和 Focal ARM64 SDK。Ubuntu 22.04 和 openEuler 均检查 OpenCV、GoogleTest 及系统库的链接路径。Bionic 烟测用 GCC 8.4 交叉链接 OpenCV 和 GoogleTest，用 GCC 7.5 交叉链接 OpenCV，并检查链接时使用的 glibc 路径和 ELF 对 glibc、libstdc++ 的版本要求。CANN 版还验证生成 `Ascend310B4` OM，并用全部五套工具链交叉链接 AscendCL。部署验收要在实际目标板运行 ARM64 应用和 OM。
