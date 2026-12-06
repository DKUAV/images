# ascend-torch-infer-server

面向昇腾 910B（ARM64）的推理服务基础镜像，基于 [ascend-peft](../ascend-peft/README_zh.md)，新增 Flask、Flask-CORS 与 MinIO Python SDK。

> English documentation: [README.md](README.md)

## 镜像概览

| 属性 | 说明 |
| --- | --- |
| 镜像地址 | `ghcr.io/dkuav/ascend-torch-infer-server:2.10.0.post7-cann9.2.0-910b-ubuntu22.04-py3.12` |
| 支持平台 | `linux/arm64` |
| 基础镜像 | [ascend-peft](../ascend-peft/README_zh.md)（`2.10.0.post7-cann9.2.0-910b-ubuntu22.04-py3.12`） |
| 默认用户 / 工作目录 / Shell | `root`（`HOME=/root`）/ `/work` / Bash（继承自父镜像） |
| 默认 SSH 模式 | `key-only`（`SSH_USER=root`，继承自父镜像） |
| 烟测策略 | 必须通过（仅需 CPU；NPU 与服务集成测试需在宿主机单独运行） |

## 快速开始

宿主机需具备昇腾 910B 驱动与 Ascend Docker Runtime（详见 [Ascend 运行指南](../luciole-ascend/README_zh.md#使用-npu)）。生产运行时请挂载应用代码并指定启动命令（MinIO 对象存储需单独部署）：

```bash
IMAGE=ghcr.io/dkuav/ascend-torch-infer-server:2.10.0.post7-cann9.2.0-910b-ubuntu22.04-py3.12
docker pull "$IMAGE"

# 无 SSH 的交互式会话
docker run --rm -it --runtime=ascend -e ASCEND_VISIBLE_DEVICES=0 -e SSH_MODE=disabled "$IMAGE"

# NPU 硬件验证
docker run --rm -i --runtime=ascend -e ASCEND_VISIBLE_DEVICES=0 -e SSH_MODE=disabled "$IMAGE" \
  bash -s < src/_tests/npu-ascend.sh
```

### 使用 Docker Compose

本地 [docker-compose.yml](docker-compose.yml) 运行已发布镜像，启用 `runtime: ascend`、映射 SSH `8101:22`、挂载 `./mount` 到 `/work`、默认暴露 8 张 NPU，并将 `${SSH_CONFIG_DIR:-./secret}` 只读挂载到 `/root/.ssh`：

```bash
export SSH_CONFIG_DIR=/srv/ascend-infer/ssh
export ASCEND_VISIBLE_DEVICES=0
sudo install -d -o root -g root -m 0700 "$SSH_CONFIG_DIR"
# 可选：添加公钥以启用 SSH 登录
# sudo install -o root -g root -m 0600 "$HOME/.ssh/id_ed25519.pub" "$SSH_CONFIG_DIR/authorized_keys"
mkdir -p src/ascend-torch-infer-server/configs
(umask 077 && touch src/ascend-torch-infer-server/configs/{zsh_history,bash_history})
docker compose -f src/ascend-torch-infer-server/docker-compose.yml up -d
```

使用 Docker Compose 2.23.1 或更新版本。首次启动前准备好历史文件，避免 Compose 将缺失的源路径创建为目录。容器内的 `/root/.zsh_history` 和 `/root/.bash_history` 会分别写到本镜像目录的 `configs/zsh_history` 和 `configs/bash_history`。需要代理时，在 `docker-compose.yml` 中填写默认留空的大小写代理变量。

## 内置内容

- **推理服务依赖（[requirements.txt](requirements.txt)）：** `flask`、`flask-cors` 与 `minio`（MinIO Python SDK）。
- **继承软件栈：** 完整继承 [ascend-peft](../ascend-peft/README_zh.md)（PyTorch/TorchNPU、PEFT、Transformers、Triton Ascend、FLA、`pycocotools`、TensorBoard、Graphviz/torchview）与 [luciole-ascend](../luciole-ascend/README_zh.md#模型编译与部署) 的部署工具（`micromamba`、AMCT、`/opt/onnx`、MindStudio Probe、AIS Bench）。
- **依赖快照保护：** 安装前 Dockerfile 会将父镜像全部已安装包版本记录至 `/opt/image-python/infer-server-constraints.txt` 作为 `pip` 约束（完整保留 PEFT 软件栈及 5 个 Triton 辅助包版本，不修改原始厂商约束），安装完成后执行 `ascend-pip-check`。

## 本地构建与测试

在原生 ARM64 宿主机仓库根目录执行（会通过 `ascend_peft` 命名上下文构建并测试本地 `luciole-ascend` 与 `ascend-peft`，但不将其纳入发布）：

```bash
git submodule update --init --recursive
uv sync --locked --extra dev
source .venv/bin/activate
python -m image_kit plan --target ascend-torch-infer-server/2.10.0.post7-cann9.2.0-910b-ubuntu22.04-py3.12 --output build-plan.json
revision=$(git rev-parse HEAD)
python -m image_kit bake --plan build-plan.json --owner dkuav \
  --revision "$revision" --platform linux/arm64 --mode load --output docker-bake.load.json
docker buildx bake -f docker-bake.load.json
python -m image_kit test --plan build-plan.json --owner dkuav \
  --revision "$revision" --platform linux/arm64
```

直接 Docker 构建（默认基于**已发布**的 `ascend-peft`，可通过 `--build-arg BASE_TAG=...` 覆盖）：

```bash
docker build -f src/ascend-torch-infer-server/Dockerfile -t ascend-torch-infer-server .
```

必过烟测会复跑两级父镜像检查、比对全部继承包版本与快照、验证 Flask CLI、通过 Flask 测试客户端检查 JSON 响应与 CORS 头，以及离线初始化 MinIO 客户端。CI 与标签细节见[构建架构](../../docs/build-architecture.md)。
