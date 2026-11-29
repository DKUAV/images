# luciole-cuda-base

共享 NVIDIA PyTorch/CUDA 基础镜像，内置系统工具、GUI/WSLg 依赖、Python 包、CMake、micromamba、网络库以及预配置的 `luciole` 账户。

> English documentation: [README.md](README.md)

## 镜像概览

| 属性 | 说明 |
| --- | --- |
| 镜像地址 | `ghcr.io/dkuav/luciole-cuda-base:pytorch26.06-py3` |
| 支持平台 | `linux/amd64`、`linux/arm64` |
| 基础镜像 | `nvcr.io/nvidia/pytorch:26.06-py3` |
| 默认用户 / 命令 | `root` / `/bin/bash`（内置 `luciole` 用户：UID/GID `1000`，免密 `sudo`） |
| 默认 SSH 模式 | `key-only`（`DEFAULT_USER=luciole`；未配置 `authorized_keys` 时仍正常启动；默认禁止 root SSH） |
| 烟测策略 | 仅报告断言失败（Advisory，不阻断发布） |

## 快速开始

```bash
docker pull ghcr.io/dkuav/luciole-cuda-base:pytorch26.06-py3
docker run --rm -it --gpus all ghcr.io/dkuav/luciole-cuda-base:pytorch26.06-py3
```

## 内置内容

| 类别 | 说明 |
| --- | --- |
| 基础环境 | `nvcr.io/nvidia/pytorch:26.06-py3`（Python、PyTorch 与 CUDA 由上游提供） |
| 系统与构建工具 | `vim`、`git`/`git-lfs`、`tmux`、`ripgrep`、`fd`、`bat`、`ffmpeg`、`landscape-common`、`gosu`、`sudo`、GCC、Ninja、GDB、CMake `4.3.2` |
| Python 包 | 共享[开发依赖清单](../../vendor/image-kit/assets/python-dev-requirements.txt)（`uv`、`ty`、`ruff`、`setuptools`、`setuptools-scm`、`hatchling`、`hatch-vcs`、`editables`、`uv_build`、`wheel`、`packaging`）及 [luciole-cuda-pip-packages.sh](../_scripts/python/luciole-cuda-pip-packages.sh) 安装的 CUDA 视觉/OpenCV 包；保留 `numpy<2.0.0` |
| Conda 环境 | `micromamba` `2.10.0`（按架构校验 SHA-256） |
| 网络库 | `libdatachannel` `v0.24.5`、`rpclib` `v2.3.0`、`iceoryx` `v2.0.8` |
| GUI / WSLg | WSLg 依赖、D-Bus、CJK 字体、Mesa、PulseAudio |
| OpenCV | apt `libopencv-dev` + pip 包（`opencv.sh` 当前未启用，不隔离 NVIDIA 自带 OpenCV） |
| 软件源 | `amd64` 使用 Canonical Azure 源，`arm64` 使用 Ubuntu Ports，均走 HTTPS（30 秒超时，最多重试 3 次）；使用上游 PyPI。派生的 dev/runtime 镜像会切换为阿里云源。 |
| 默认环境 | `EDITOR=vim`、`VISUAL=vim`、`TZ=Asia/Shanghai`，沿用上游工作目录 |

## 使用说明

### Micromamba

可使用 `micromamba` 创建独立的 Conda 环境，避免影响基础 Python 环境：

```bash
micromamba --version
micromamba create -y -p "$HOME/envs/tools" -c conda-forge python=3.11
micromamba run -p "$HOME/envs/tools" python --version
```

### 用户身份与 SSH

容器命令的执行身份由 Dockerfile `USER` 决定（即使覆盖 `ENTRYPOINT` 也生效）；共享入口脚本（`/usr/local/bin/docker-entrypoint`）按 `SSH_MODE` 与 `DEFAULT_USER` 启动 `sshd`（`APP_USER` 仅作描述性元数据）。

- **公钥登录（默认 `SSH_MODE=key-only`）：** 通过 `docker exec` 或宿主机挂载将公钥写入 `/home/luciole/.ssh/authorized_keys`（`.ssh` 权限 `0700`，`authorized_keys` 权限 `0600`）。文件缺失或为空时容器会记录提示并继续启动。
- **密码登录：** `luciole` 账户默认锁定且无内置密码。传入 `-e SSH_MODE=password`，挂载权限受限的非空密码文件并设置 `SSH_PASSWORD_FILE`：

  ```bash
  docker run -dit --gpus all -p 2222:22 \
    -e SSH_MODE=password \
    -e SSH_PASSWORD_FILE=/run/secrets/ssh-password \
    -v "$HOME/.config/luciole/ssh-password:/run/secrets/ssh-password:ro" \
    ghcr.io/dkuav/luciole-cuda-base:pytorch26.06-py3
  ssh -p 2222 luciole@localhost
  ```

- **关闭 SSH：** 无需 SSH 时传入 `-e SSH_MODE=disabled`。
- **Root SSH：** 默认禁止（`DEFAULT_USER=luciole`）。设为 `DEFAULT_USER=root` 时，公钥模式读取 `/root/.ssh/authorized_keys`，密码模式必须挂载非空 `SSH_PASSWORD_FILE`。仅在可信网络暴露 22 端口。

## 本地构建与测试

### 清单 / Bake 构建（推荐）

先按[根文档](../../README_zh.md#本地构建与烟测)初始化 `vendor/image-kit` 子模块和开发环境，再在仓库根目录执行（ARM64 主机改用 `linux/arm64`）：

```bash
python -m image_kit plan --target luciole-cuda-base/pytorch26.06-py3 --output build-plan.json
revision=$(git rev-parse HEAD)
python -m image_kit bake --plan build-plan.json --owner dkuav \
  --repository dkuav/images --revision "$revision" --platform linux/amd64 \
  --mode load --output docker-bake.load.json
docker buildx bake --file docker-bake.load.json
python -m image_kit test --plan build-plan.json --owner dkuav \
  --revision "$revision" --platform linux/amd64
```

### 直接 Docker / Compose 构建

基础镜像的 `docker-compose.yml` 仅用于构建：

```bash
cd src/luciole-cuda-base
docker compose build
# 或在仓库根目录执行：
docker build -f src/luciole-cuda-base/Dockerfile -t luciole-cuda-base .
```

### 构建参数

标准构建使用 [image.yml](image.yml) 中的值；修改默认值时请同步更新 Dockerfile。

| 参数 | 默认值 | 说明 |
| --- | --- | --- |
| `BASE_IMAGE` | `nvcr.io/nvidia/pytorch:26.06-py3` | 上游基础镜像（可在清单中固定 digest） |
| `TZ` | `Asia/Shanghai` | 容器时区 |
| `SYSTEM_UPGRADE` | `true` | 系统初始化时升级 apt 软件包 |
| `CMAKE_VERSION` | `4.3.2` | CMake 版本 |
| `MICROMAMBA_VERSION` | `2.10.0-0` | Micromamba 发布标签 |
| `MICROMAMBA_SHA256_AMD64` / `_ARM64` | 固定于 `image.yml` | 各架构二进制的 SHA-256 校验值 |
| `LIBDATACHANNEL_VERSION` | `v0.24.5` | `libdatachannel` 版本 |
| `RPCLIB_VERSION` | `v2.3.0` | `rpclib` 版本 |
| `ICEORYX_VERSION` | `v2.0.8` | `iceoryx` 版本 |
| `USERNAME` | `luciole` | 托管非 root 账户名（须与子镜像一致） |
| `USER_UID` / `USER_GID` | `1000` / `1000` | 账户 UID 与 GID |
| `USER_GROUPS` | *（空）* | 逗号分隔的已有附加用户组（`root` 必须为空） |

## 已知上游事项

- **OpenCV：** `opencv.sh` 当前未启用，因此不隔离 NVIDIA 自带 OpenCV，也不保证 `find_package(OpenCV)` 解析到 apt 版本。Advisory 烟测会检查 CMake 是否解析到 apt 所属的 OpenCV 且 CMake、头文件与运行库版本一致，并单独检查 Python `cv2` 导入。
- **历史排查记录：** 参见 [OpenCV 状态分析](../../docs/opencv-status.md)与[链接器诊断](../../docs/ld-cache-notes.md)（当前 Dockerfile 不包含 HPC-X 修复步骤）。
- **架构与标签规范：** 参见[构建架构](../../docs/build-architecture.md)与[清单参考](../../docs/manifest-reference.md)。
