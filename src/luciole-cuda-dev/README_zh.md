# luciole-cuda-dev

交互式 CUDA 开发镜像，在 [luciole-cuda-base](../luciole-cuda-base/README_zh.md) 基础上增加 ROS 2 Jazzy、LLVM 21、预配置的 zsh/Neovim 开发环境以及预缓存的 pre-commit 环境。

> English documentation: [README.md](README.md)

## 镜像概览

| 属性 | 说明 |
| --- | --- |
| 镜像地址 | `ghcr.io/dkuav/luciole-cuda-dev:pytorch26.06-py3` |
| 支持平台 | `linux/amd64`、`linux/arm64` |
| 基础镜像 | [luciole-cuda-base](../luciole-cuda-base/README_zh.md)（`pytorch26.06-py3`） |
| 默认用户 / 工作目录 / Shell | `luciole`（`1000:1000`，免密 `sudo`）/ `/home/luciole` / `/bin/zsh` |
| 默认 SSH 模式 | `key-only`（`SSH_USER=luciole`；未配置 `authorized_keys` 时仍正常启动；默认禁止 root SSH） |
| 烟测策略 | 必须通过（Required，断言失败将阻断发布） |

## 快速开始

```bash
docker pull ghcr.io/dkuav/luciole-cuda-dev:pytorch26.06-py3
docker run --rm -it --gpus all ghcr.io/dkuav/luciole-cuda-dev:pytorch26.06-py3
```

在已配置 NVIDIA GPU 支持的 Docker 主机上，也可以通过 Compose 启动（自动申请全部 GPU 并映射 SSH `2222:22`）：

```bash
cd src/luciole-cuda-dev
mkdir -p mount configs
install -d -m 700 .ssh
(umask 077 && touch configs/zsh_history configs/bash_history)
docker compose up -d
# 在 WSLg / X11 宿主机上叠加 GUI overlay：
# docker compose -f docker-compose.yml -f docker-compose.wslg.yml up -d
docker compose exec -T app python -c 'import torch; assert torch.cuda.is_available(), "CUDA unavailable"; print(torch.cuda.get_device_name(0))'
docker compose exec app zsh
```

使用 Docker Compose 2.23.1 或更新版本。以下挂载需要对容器用户（UID 1000）可写，运行 `docker compose down` 后仍会保留。

- `./mount` 是工作区，`docker compose exec` 从容器内的 `/work` 开始。
- `./.ssh` 保存 SSH 配置。将公钥加入 `./.ssh/authorized_keys`，权限设为 `0600`。SSH 登录后位于 `/home/luciole`。
- `./configs/zsh_history` 和 `./configs/bash_history` 分别挂载到容器内的 `~/.zsh_history` 和 `~/.bash_history`。首次启动前先用上面的 `touch` 准备文件，避免 Compose 将缺失的源路径创建为目录。

使用代理时，在 `docker-compose.yml` 中填写默认留空的大小写代理变量。CUDA dev 使用宿主机 IPC，供多进程训练使用。

## 内置内容

| 类别 | 说明 |
| --- | --- |
| 基础环境 | 继承自 [luciole-cuda-base](../luciole-cuda-base/README_zh.md)（PyTorch/CUDA、Python 开发/构建/视觉包、CMake、micromamba、网络库、WSLg、SSH） |
| ROS 2 | Jazzy `ros-base`（SHA-256 校验的 `ros2-apt-source`）、`colcon`、`rosdep`、`rosinstall-generator` |
| LLVM | LLVM 21：`clang-format`、`clang-tidy`、`lldb` |
| 开发环境 | `zsh`、Oh My Zsh、Neovim + NvChad（启用共享 `ty` Python LSP）、`starship`、`nvm`、`fzf`、`eza`、`zoxide`、`Atuin`、`Sheldon`、`Witr`（按架构校验固定二进制，为 `luciole` 配置） |
| Pre-commit | 按共享配置预缓存的 hook 环境 |
| 软件源 | 构建阶段使用上游源；安装完成后将持久化的 `apt` 与 `pip` 源切换为阿里云 |

## 使用说明

### ROS 2 与 WSLg

- **ROS 2** 不会在进入 shell 时自动加载。可在 zsh（或 Bash）中运行 `load_ros` 加载 `/opt/ros/jazzy/setup.<shell>`，或手动 `source`。
- **WSLg / X11：** 需要桌面转发时可叠加可选的 [docker-compose.wslg.yml](docker-compose.wslg.yml)（`docker compose -f docker-compose.yml -f docker-compose.wslg.yml up -d`），挂载 `/tmp/.X11-unix`、`/mnt/wslg` 并转发 `DISPLAY`、`WAYLAND_DISPLAY`、`XDG_RUNTIME_DIR` 与 `PULSE_SERVER`。默认 [docker-compose.yml](docker-compose.yml) 不包含这些挂载，以便在无图形界面的 Linux 服务器上干净运行。

### 用户身份与 SSH

容器命令由 Dockerfile `USER` 以 `luciole` 身份运行（需要 root 会话时请显式传入 `--user root`）。共享入口脚本（`/usr/local/bin/docker-entrypoint`）按 `SSH_MODE` 与 `SSH_USER` 管理 `sshd`：

- **公钥登录（默认 `SSH_MODE=key-only`）：** 将公钥写入 `/home/luciole/.ssh/authorized_keys`（`.ssh` 权限 `0700`，`authorized_keys` 权限 `0600`）。公钥文件缺失或为空时仅记录提示，不影响容器启动。
- **密码登录：** 传入 `-e SSH_MODE=password`，挂载权限受限的非空密码文件并设置 `SSH_PASSWORD_FILE`：

  ```bash
  docker run -dit --gpus all -p 2222:22 \
    -e SSH_MODE=password \
    -e SSH_PASSWORD_FILE=/run/secrets/ssh-password \
    -v "$HOME/.config/luciole/ssh-password:/run/secrets/ssh-password:ro" \
    ghcr.io/dkuav/luciole-cuda-dev:pytorch26.06-py3
  ssh -p 2222 luciole@localhost
  ```

- **关闭 SSH：** 传入 `-e SSH_MODE=disabled`。
- **Root SSH：** 默认禁止（`SSH_USER=luciole`）。如需覆盖配置，参见 [luciole-cuda-base SSH 说明](../luciole-cuda-base/README_zh.md#用户身份与-ssh)。Compose 默认映射 `2222:22`，不内置凭据。

## 本地构建与测试

### 清单 / Bake 构建（推荐）

先按[根文档](../../README_zh.md#本地构建与烟测)初始化 `vendor/image-kit` 和 uv，再在仓库根目录执行（ARM64 主机改用 `linux/arm64`）。选择 `luciole-cuda-dev` 会通过 `internal_base` 命名上下文自动构建并测试当前工作区的 `luciole-cuda-base`：

```bash
python -m image_kit plan --target luciole-cuda-dev/pytorch26.06-py3 --output build-plan.json
revision=$(git rev-parse HEAD)
python -m image_kit bake --plan build-plan.json --owner dkuav \
  --repository dkuav/images --revision "$revision" --platform linux/amd64 \
  --mode load --output docker-bake.load.json
docker buildx bake --file docker-bake.load.json
python -m image_kit test --plan build-plan.json --owner dkuav \
  --revision "$revision" --platform linux/amd64
```

### 直接 Docker / Compose 构建

直接构建默认拉取**已发布**的 `luciole-cuda-base` 镜像：

```bash
cd src/luciole-cuda-dev
docker compose build
# 或在仓库根目录执行：
docker build -f src/luciole-cuda-dev/Dockerfile -t luciole-cuda-dev .
```

### 构建参数

标准构建使用 [image.yml](image.yml) 中的值；修改默认值时请同步更新 Dockerfile。

| 参数 | 默认值 | 说明 |
| --- | --- | --- |
| `BASE_IMAGE` | `ghcr.io/dkuav/luciole-cuda-base:${BASE_TAG}` | 直接构建的回退基础镜像（Bake 模式会被命名上下文覆盖） |
| `BASE_TAG` | `pytorch26.06-py3` | 直接 Docker/Compose 构建使用的父镜像标签 |
| `ROS_DISTRO` | `jazzy` | ROS 2 发行版 |
| `ROS_TARGET` | `ros-base` | ROS 2 元包目标 |
| `USERNAME` | `luciole` | 托管账户名（须与 `luciole-cuda-base` 一致） |

CI、标签与发布规则详见[构建架构](../../docs/build-architecture.md)与[清单参考](../../docs/manifest-reference.md)。
