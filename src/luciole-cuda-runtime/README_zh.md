# luciole-cuda-runtime

在 base 上增加 ROS 2 Jazzy 的运行镜像，继承系统开发工具、Python 包、CMake 与网络库，不添加 dev 专属 shell 和 LLVM 扩展。

> English documentation: [README.md](README.md)

## 镜像地址与平台

`ghcr.io/dkuav/luciole-cuda-runtime:pytorch26.06-py3` — `linux/amd64` 和 `linux/arm64`。
Main 更新显式 variant 通道。构建标签包含 variant、SHA12 和运行批次/重试号；正式版本提升已验证构建，不重新构建。

## 内容

| 类别 | 说明 |
| --- | --- |
| 基础 | [luciole-cuda-base](../luciole-cuda-base/README_zh.md)：PyTorch/CUDA、工具、pip 包、CMake、micromamba、网络库与用户 |
| Python 构建工具 | 继承 setuptools、setuptools-scm、Hatchling、hatch-vcs、editables、uv_build、wheel 和 packaging |
| ROS 2 | Jazzy `ros-base`、colcon、rosdep 和 rosinstall-generator |
| 软件源 | 所有软件安装完成后切换至 Aliyun apt/pip 源；构建过程使用上游源 |
| SSH / GUI | 从 base 继承 SSH 服务端和 WSLg 依赖 |

## 用户与入口脚本

默认容器用户为 `luciole`，默认命令为 `/bin/bash`。配置的 `luciole` 账户 UID/GID 为 1000，具有免密 sudo 权限。工作目录为 `/home/luciole`。

身份由 Dockerfile 的 `USER` 决定，即使覆盖 ENTRYPOINT 也保持该身份。共享入口脚本按 `SSH_MODE` 启动 sshd，再执行用户命令。默认是 password 模式，但 `luciole` 初始锁定且镜像内没有密码；默认 `DEFAULT_USER=luciole` 时禁止 root SSH 登录。`APP_USER` 仅是描述性元数据。需要 root 会话时显式使用 `docker run --user root`。

## 构建参数

标准构建使用[清单](image.yml)中的值；直接构建仍可使用 Dockerfile 默认值。修改默认值时同步更新两者。

| 参数 | 默认值 | 含义 |
| --- | --- | --- |
| `BASE_IMAGE` | `ghcr.io/dkuav/luciole-cuda-base:${BASE_TAG}` | 直接构建的回退值；Bake 注入当前工作区的 base context |
| `BASE_TAG` | `pytorch26.06-py3` | 直接 Docker/Compose 构建的兼容参数 |
| `ROS_DISTRO` | `jazzy` | ROS 发行版 |
| `ROS_TARGET` | `ros-base` | ROS 安装目标 |
| `USERNAME` | `luciole` | 配置的账户名，必须与内部基础镜像一致 |

## 快速开始

```bash
docker pull ghcr.io/dkuav/luciole-cuda-runtime:pytorch26.06-py3
docker run --rm -it --gpus all ghcr.io/dkuav/luciole-cuda-runtime:pytorch26.06-py3
```

## 清单构建与测试

按[根文档](../../README_zh.md#本地构建与烟测)安装工具，ARM64 宿主机使用原生 `linux/arm64` 平台。

```bash
# 安装工具后在仓库根目录执行。
python -m image_kit plan --target luciole-cuda-runtime/pytorch26.06-py3 --output build-plan.json
revision=$(git rev-parse HEAD)
python -m image_kit bake --plan build-plan.json --owner dkuav \
  --repository dkuav/images --revision "$revision" --platform linux/amd64 \
  --mode load --output docker-bake.load.json
docker buildx bake --file docker-bake.load.json
python -m image_kit test --plan build-plan.json --owner dkuav \
  --revision "$revision" --platform linux/amd64
```

Bake 流程构建当前工作区的依赖，只有显式选择的镜像标记为发布。Required：断言失败阻断发布。 Docker、构建或缺失脚本错误始终导致失败，包括 advisory 镜像。

## Compose 与直接构建

```bash
cd src/luciole-cuda-runtime
docker compose build
# 在仓库根目录：
docker build -f src/luciole-cuda-runtime/Dockerfile -t luciole-cuda-runtime .
```

直接通过 Docker/Compose 构建最终镜像时，默认使用已发布的 base。验证当前工作区依赖时使用 Bake。Base Compose 仅用于构建。dev/runtime Compose 配置交互终端和 SSH `2222:22` 映射。

在已为 Docker 配置 NVIDIA GPU 支持的宿主机上，从当前镜像目录运行以下命令。Compose 会申请全部 NVIDIA GPU。

```bash
docker compose up -d
docker compose exec -T app python -c 'import torch; assert torch.cuda.is_available(), "CUDA unavailable"; print(torch.cuda.get_device_name(0))'
```

## SSH

```bash
docker run -dit --gpus all -p 2222:22 -e SSH_PASSWORD_FILE=/run/secrets/ssh-password \
  -v "$HOME/.config/luciole/ssh-password:/run/secrets/ssh-password:ro" ghcr.io/dkuav/luciole-cuda-runtime:pytorch26.06-py3
ssh -p 2222 luciole@localhost
```

运行上述示例前，请在宿主机创建非空的 `$HOME/.config/luciole/ssh-password` 密码文件并限制其读取权限。默认 `SSH_MODE=password` 会启动 sshd，但 `luciole` 初始锁定。密码登录需挂载非空密码文件并设置 `SSH_PASSWORD_FILE`。使用公钥登录时，设置 `SSH_MODE=key-only`，并在登录前将公钥添加到 `/home/luciole/.ssh/authorized_keys`。不使用 SSH 时设为 `disabled`。默认 `DEFAULT_USER=luciole` 时禁止 root SSH 登录；host key 在容器启动时确保存在。仅向可信接口映射 22 端口。Compose 映射宿主机 2222 端口，但不提供凭据。

入口脚本仅允许 `DEFAULT_USER` 选定的账号通过 SSH 登录。选择 `DEFAULT_USER=root` 时，公钥登录使用 `/root/.ssh/authorized_keys`。root 密码登录必须挂载非空的 `SSH_PASSWORD_FILE`。root SSH 具有完整容器权限。容器命令的执行用户由 Dockerfile 的 `USER` 决定。

## ROS 2 配置

共享 ROS 2 安装脚本使用固定版本的 Ubuntu `ros2-apt-source` 包，并校验 SHA-256。

使用 ROS 前执行 `source /opt/ros/jazzy/setup.bash`。Runtime 不添加 devshell、`load_ros` 别名或 LLVM，默认命令保持 Bash。

配置与发布细节见[构建架构](../../docs/build-architecture.md)和[清单参考](../../docs/manifest-reference.md)。

Dockerfile 通过 `--distro` 和 `--target` 显式传递清单的 ROS 配置；对应安装脚本不再读取配置环境变量。附加用户组由 base 清单的 `USER_GROUPS` 配置，并由本镜像继承。

共享脚本和资产来自固定提交的 `vendor/image-kit` submodule；Luciole 扩展保留在 `src/_scripts/` 和 `src/_assets/`。清单声明每个复制输入，构建前先执行 `git submodule update --init --recursive`。

共享入口命令安装为 `/usr/local/bin/docker-entrypoint`。公钥模式下，`authorized_keys` 缺失或为空时会记录一条提示并继续启动。使用镜像自带的 `.ssh` 时，可通过 `docker exec` 添加公钥。如果使用挂载，请在宿主机上更新公钥文件。`.ssh` 和 `authorized_keys` 的权限分别设为 `0700` 和 `0600`。

公共工具中的 `gosu` 和 `sudo` 由 image-kit 安装，`landscape-common` 由本地 `luciole-dev-tools.sh` 补充；CUDA dev/runtime 从 base 继承。

清单通过 `variants[].tests[].library` 显式声明共享烟测辅助脚本；固定版本的 image-kit 包负责执行构建及烟测契约。

发布名称由 YAML `name` 决定，不要求与目录名相同，并使用显式 variant 通道。已验证构建标签为 `<variant>-<sha12>-<run-id>-<attempt>`；正式 `<variant>-vMAJOR.MINOR.PATCH` 标签从成功的 main 发布收据提升。所有必需原生任务通过后才更新公开标签，历史制品保留。
