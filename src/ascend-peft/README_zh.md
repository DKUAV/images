# ascend-peft

面向昇腾 910B（ARM64）的微调与模型可视化镜像，基于 [luciole-ascend](../luciole-ascend/README_zh.md)，新增 PEFT、Transformers、Triton Ascend、Flash Linear Attention、Graphviz/torchview、pycocotools 与 TensorBoard。

> English documentation: [README.md](README.md)

## 镜像概览

| 属性 | 说明 |
| --- | --- |
| 镜像地址 | `ghcr.io/dkuav/ascend-peft:2.10.0.post7-cann9.2.0-910b-ubuntu22.04-py3.12` |
| 支持平台 | `linux/arm64` |
| 基础镜像 | [luciole-ascend](../luciole-ascend/README_zh.md)（`2.10.0.post7-cann9.2.0-910b-ubuntu22.04-py3.12`） |
| 默认用户 / 工作目录 / Shell | `root`（`HOME=/root`）/ `/work` / Bash（继承自父镜像） |
| 默认 SSH 模式 | `key-only`（`SSH_USER=root`，继承自父镜像） |
| 软件源 | 保持上游 `apt` 与 `pip` 源 |
| 烟测策略 | 必须通过（仅需 CPU；NPU 与 FLA 硬件验证需在宿主机单独运行） |

## 快速开始

### 交互式运行

宿主机需具备昇腾 910B 驱动与 Ascend Docker Runtime（详见[父镜像运行指南](../luciole-ascend/README_zh.md#使用-npu)）：

```bash
IMAGE=ghcr.io/dkuav/ascend-peft:2.10.0.post7-cann9.2.0-910b-ubuntu22.04-py3.12
docker pull "$IMAGE"

# 无 SSH 的交互式会话
docker run --rm -it --runtime=ascend -e ASCEND_VISIBLE_DEVICES=0 -e SSH_MODE=disabled "$IMAGE"

# NPU 硬件验证
docker run --rm -i --runtime=ascend -e ASCEND_VISIBLE_DEVICES=0 -e SSH_MODE=disabled "$IMAGE" \
  bash -s < src/_tests/npu-ascend.sh
```

### 使用 Docker Compose

本地 [docker-compose.yml](docker-compose.yml) 运行已发布镜像，映射 SSH `8101:22`、挂载 `./mount` 到 `/work`、默认暴露 8 张 NPU，并将 `${SSH_CONFIG_DIR:-./secret}` 只读挂载到 `/root/.ssh`：

```bash
export SSH_CONFIG_DIR=/srv/ascend-peft/ssh
export ASCEND_VISIBLE_DEVICES=0
sudo install -d -o root -g root -m 0700 "$SSH_CONFIG_DIR"
# 可选：添加公钥以启用 SSH 登录
# sudo install -o root -g root -m 0600 "$HOME/.ssh/id_ed25519.pub" "$SSH_CONFIG_DIR/authorized_keys"
mkdir -p src/ascend-peft/configs
(umask 077 && touch src/ascend-peft/configs/{zsh_history,bash_history})
docker compose -f src/ascend-peft/docker-compose.yml up -d
```

使用 Docker Compose 2.23.1 或更新版本。首次启动前准备好历史文件，避免 Compose 将缺失的源路径创建为目录。容器内的 `/root/.zsh_history` 和 `/root/.bash_history` 会分别写到本镜像目录的 `configs/zsh_history` 和 `configs/bash_history`。需要代理时，在 `docker-compose.yml` 中填写默认留空的大小写代理变量。

## 内置内容

### 应用软件包

通过本镜像 [requirements.txt](requirements.txt) 与[视觉依赖](../_assets/ascend-vision-requirements.txt)及父镜像共享开发工具统一解析安装：

- **训练与大模型栈：** `accelerate==1.15.0`、`peft==0.21.2`、`transformers==5.22.1`、`tokenizers==0.23.3`、`huggingface-hub`、`openai>=1.0`、`einops`、`torchmetrics`、`tensorboard`
- **Triton 与 Flash Linear Attention：** `triton-ascend==3.6.0`（来自 Triton Ascend 官方索引）与 `flash-linear-attention[npu]>=0.5`
- **视觉与可视化：** `torchvision==0.25.0+cpu`（来自 PyTorch CPU 索引，匹配 Torch 2.10.0 / TorchNPU）、`pillow`、`pycocotools`、`opencv-contrib-python`、`scikit-image`、`h5py`、`graphviz>=0.20`、`torchview>=0.2.7`（复用父镜像的 Graphviz `dot`）
- **继承的部署工具：** `micromamba`、AMCT、ONNX 工具（`/opt/onnx`）、MindStudio Probe 以及 AIS Bench / `aclruntime`（详见[模型编译与部署](../luciole-ascend/README_zh.md#模型编译与部署)）

### Triton Ascend 依赖版本覆盖

为满足 Python 3.12 下预编译 `triton-ascend==3.6.0` wheel 的依赖要求，Dockerfile 保留原始 `/opt/image-python/base-constraints.txt` 不变，仅在派生的 `/opt/image-python/peft-constraints.txt` 中放宽以下 5 个辅助包版本：

| 软件包 | 子镜像版本 |
| --- | --- |
| `attrs` | `24.2.0` |
| `numpy` | `1.26.4` |
| `scipy` | `1.13.1` |
| `decorator` | `5.1.1` |
| `psutil` | `6.0.0` |

Torch、TorchNPU、CANN 及所有其他已记录的父镜像包版本均继续锁定，并通过 `ascend-pip-check` 校验（不使用 `--no-deps`）。

> **CANN 版本提示：** 上游 [FLA 安装文档](https://github.com/fla-org/flash-linear-attention/blob/main/INSTALL.md) 测试的 A2 环境为 CANN 9.1.0，本镜像使用 CANN 9.2.0；部署前请在目标 NPU 主机上验证实际算子执行。

## 验证与使用技巧

### 在 NPU 宿主机验证 Flash Linear Attention

通过 `src/_tests/npu-ascend.sh` 后，可运行以下前向/反向测试验证 FLA：

```bash
docker run --rm -i --runtime=ascend -e ASCEND_VISIBLE_DEVICES=0 -e SSH_MODE=disabled "$IMAGE" python3 - <<'PYTHON'
import torch
import torch_npu
from fla.ops.linear_attn import chunk_linear_attn

q, k, v = [torch.randn(1, 128, 2, 32, device="npu", dtype=torch.float16,
                       requires_grad=True) for _ in range(3)]
output, _ = chunk_linear_attn(q, k, v, normalize=False)
assert torch.isfinite(output).all().item()
output.float().sum().backward()
for tensor in (q, k, v):
    assert tensor.grad is not None and torch.isfinite(tensor.grad).all().item()
torch.npu.synchronize()
print("FLA NPU forward/backward passed")
PYTHON
```

### 离线 Editable 安装

若项目的运行时依赖均已包含在镜像中，可使用以下命令进行离线 editable 安装：

```bash
python3 -m pip install --no-index --no-deps --no-build-isolation --editable .
```

*（普通的隔离构建仍需访问索引以获取构建依赖。）*

## 本地构建与测试

在原生 ARM64 宿主机仓库根目录执行（会通过 `ascend_base` 命名上下文构建并测试本地 `luciole-ascend`，但不将其纳入发布）：

```bash
git submodule update --init --recursive
uv sync --locked --extra dev
source .venv/bin/activate
python -m image_kit plan --target ascend-peft/2.10.0.post7-cann9.2.0-910b-ubuntu22.04-py3.12 --output build-plan.json
revision=$(git rev-parse HEAD)
python -m image_kit bake --plan build-plan.json --owner dkuav \
  --revision "$revision" --platform linux/arm64 --mode load --output docker-bake.load.json
docker buildx bake -f docker-bake.load.json
python -m image_kit test --plan build-plan.json --owner dkuav \
  --revision "$revision" --platform linux/arm64
```

直接 Docker 构建（默认基于**已发布**的 `luciole-ascend`，可通过 `--build-arg BASE_TAG=...` 覆盖）：

```bash
docker build -f src/ascend-peft/Dockerfile -t ascend-peft .
```

必过烟测会复跑全部父镜像检查，核对所有锁定的父级包版本（仅允许上述 5 个 Triton 辅助包变动），并验证 Triton/FLA 导入、TorchVision CPU NMS、OpenAI SDK、Graphviz/torchview 渲染、`pycocotools`、TensorBoard `SummaryWriter`，以及 `setuptools`、`setuptools-scm`、`hatchling`、`uv_build` 的离线与隔离构建。CI 与标签细节见[构建架构](../../docs/build-architecture.md)。
