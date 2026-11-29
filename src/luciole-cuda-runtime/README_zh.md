# luciole-cuda-runtime

CUDA 运行时镜像，在 [luciole-cuda-base](../luciole-cuda-base/README_zh.md) 基础上增加 ROS 2 Jazzy。保留了基础系统工具、Python 包、CMake 与网络库，但不包含开发 shell、LLVM 21 及 pre-commit 缓存。

> English documentation: [README.md](README.md)

## 镜像概览

| 属性 | 说明 |
| --- | --- |
| 镜像地址 | `ghcr.io/dkuav/luciole-cuda-runtime:pytorch26.06-py3` |
| 支持平台 | `linux/amd64`、`linux/arm64` |
| 基础镜像 | [luciole-cuda-base](../luciole-cuda-base/README_zh.md)（`pytorch26.06-py3`） |
| 默认用户 / 工作目录 / Shell | `luciole`（`1000:1000`，免密 `sudo`）/ `/home/luciole` / `/bin/bash` |
| 默认 SSH 模式 | `key-only`（`DEFAULT_USER=luciole`；未配置 `authorized_keys` 时仍正常启动；默认禁止 root SSH） |
| 烟测策略 | 必须通过（Required，断言失败将阻断发布） |

## 快速开始

```bash
docker pull ghcr.io/dkuav/luciole-cuda-runtime:pytorch26.06-py3
docker run --rm -it --gpus all ghcr.io/dkuav/luciole-cuda-runtime:pytorch26.06-py3
```

在已配置 NVIDIA GPU 支持的 Docker 主机上，也可以通过 Compose 启动（自动申请全部 GPU 并映射 SSH `2222:22`）：

```bash
cd src/luciole-cuda-runtime
docker compose up -d
docker compose exec -T app python -c 'import torch; assert torch.cuda.is_available(), "CUDA unavailable"; print(torch.cuda.get_device_name(0))'
```

## 内置内容

| 类别 | 说明 |
| --- | --- |
| 基础环境 | 继承自 [luciole-cuda-base](../luciole-cuda-base/README_zh.md)（PyTorch/CUDA、Python 开发/构建/视觉包、CMake、micromamba、网络库、WSLg、SSH） |
| ROS 2 | Jazzy `ros-base`（SHA-256 校验的 `ros2-apt-source`）、`colcon`、`rosdep`、`rosinstall-generator` |
| 软件源 | 构建阶段使用上游源；安装完成后将持久化的 `apt` 与 `pip` 源切换为阿里云 |

## 使用说明

### ROS 2

ROS 2 不会自动加载，使用前请运行 `source /opt/ros/jazzy/setup.bash`。（与 `luciole-cuda-dev` 不同，本镜像不包含 zsh、`load_ros` 别名与 LLVM。）

### 用户身份与 SSH

容器命令由 Dockerfile `USER` 以 `luciole` 身份运行（`APP_USER` 仅作描述性元数据；需要 root 会话时请显式传入 `--user root`）。共享入口脚本（`/usr/local/bin/docker-entrypoint`）负责管理 `sshd`：

- **公钥登录（默认 `SSH_MODE=key-only`）：** 将公钥写入 `/home/luciole/.ssh/authorized_keys`（`.ssh` 权限 `0700`，`authorized_keys` 权限 `0600`）。公钥文件缺失或为空时仅记录提示，不影响容器启动。
- **密码登录：** 传入 `-e SSH_MODE=password`，挂载权限受限的非空密码文件并设置 `SSH_PASSWORD_FILE`：

  ```bash
  docker run -dit --gpus all -p 2222:22 \
    -e SSH_MODE=password \
    -e SSH_PASSWORD_FILE=/run/secrets/ssh-password \
    -v "$HOME/.config/luciole/ssh-password:/run/secrets/ssh-password:ro" \
    ghcr.io/dkuav/luciole-cuda-runtime:pytorch26.06-py3
  ssh -p 2222 luciole@localhost
  ```

- **关闭 SSH：** 传入 `-e SSH_MODE=disabled`。
- **Root SSH：** 默认禁止（`DEFAULT_USER=luciole`）。如需覆盖配置，参见 [luciole-cuda-base SSH 说明](../luciole-cuda-base/README_zh.md#用户身份与-ssh)。Compose 默认映射 `2222:22`，不内置凭据。

## 本地构建与测试

### 清单 / Bake 构建（推荐）

先按[根文档](../../README_zh.md#本地构建与烟测)初始化 `vendor/image-kit` 和 uv，再在仓库根目录执行（ARM64 主机改用 `linux/arm64`）。选择 `luciole-cuda-runtime` 会通过 `internal_base` 命名上下文自动构建并测试当前工作区的 `luciole-cuda-base`：

```bash
python -m image_kit plan --target luciole-cuda-runtime/pytorch26.06-py3 --output build-plan.json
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
cd src/luciole-cuda-runtime
docker compose build
# 或在仓库根目录执行：
docker build -f src/luciole-cuda-runtime/Dockerfile -t luciole-cuda-runtime .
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
