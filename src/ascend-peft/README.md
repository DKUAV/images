# ascend-peft

ARM64 Ascend 910B fine-tuning and model visualization image derived from [luciole-ascend](../luciole-ascend/README.md), adding PEFT, Transformers, Triton Ascend, Flash Linear Attention, Graphviz/torchview, pycocotools, and TensorBoard.

> 中文文档：[README_zh.md](README_zh.md)

## Overview

| Property | Value |
| --- | --- |
| Registry | `ghcr.io/dkuav/ascend-peft:2.10.0.post7-cann9.2.0-910b-ubuntu22.04-py3.12` |
| Platform | `linux/arm64` |
| Base image | [luciole-ascend](../luciole-ascend/README.md) (`2.10.0.post7-cann9.2.0-910b-ubuntu22.04-py3.12`) |
| Default user / workdir / shell | `root` (`HOME=/root`) / `/work` / Bash (inherited) |
| Default SSH mode | `key-only` (`SSH_USER=root`, inherited) |
| Mirrors | Upstream `apt` and `pip` sources |
| Smoke policy | Required (CPU-only; run NPU & FLA checks separately on an NPU host) |

## Quick Start

### Interactive Container

Requires an ARM64 host with Ascend 910B driver and Ascend Docker Runtime (see [parent runtime guide](../luciole-ascend/README.md#running-with-an-npu)):

```bash
IMAGE=ghcr.io/dkuav/ascend-peft:2.10.0.post7-cann9.2.0-910b-ubuntu22.04-py3.12
docker pull "$IMAGE"

# Interactive shell without SSH
docker run --rm -it --runtime=ascend -e ASCEND_VISIBLE_DEVICES=0 -e SSH_MODE=disabled "$IMAGE"

# Hardware NPU verification
docker run --rm -i --runtime=ascend -e ASCEND_VISIBLE_DEVICES=0 -e SSH_MODE=disabled "$IMAGE" \
  bash -s < src/_tests/npu-ascend.sh
```

### Running with Docker Compose

The local [docker-compose.yml](docker-compose.yml) runs the published image with SSH on port `8101:22`, `./mount` at `/work`, eight default visible NPUs, and mounts `${SSH_CONFIG_DIR:-./secret}` read-only at `/root/.ssh`:

```bash
export SSH_CONFIG_DIR=/srv/ascend-peft/ssh
export ASCEND_VISIBLE_DEVICES=0
sudo install -d -o root -g root -m 0700 "$SSH_CONFIG_DIR"
# Optional: add your public key to enable SSH login
# sudo install -o root -g root -m 0600 "$HOME/.ssh/id_ed25519.pub" "$SSH_CONFIG_DIR/authorized_keys"
mkdir -p src/ascend-peft/configs
(umask 077 && touch src/ascend-peft/configs/{zsh_history,bash_history})
docker compose -f src/ascend-peft/docker-compose.yml up -d
```

Use Docker Compose 2.23.1 or later. Create the history files before the first start so Compose does not create directories at those paths. The container writes `/root/.zsh_history` and `/root/.bash_history` to `configs/zsh_history` and `configs/bash_history` in this image directory. To use a proxy, fill in the empty upper- and lowercase proxy variables in `docker-compose.yml`.

## What's Included

### Application Packages

Installed via [requirements.txt](requirements.txt) together with [vision requirements](../_assets/ascend-vision-requirements.txt) and the parent's shared Python dev tools:

- **Training & LLM stack:** `accelerate==1.15.0`, `peft==0.21.2`, `transformers==5.22.1`, `tokenizers==0.23.3`, `huggingface-hub`, `openai>=1.0`, `einops`, `torchmetrics`, `tensorboard`
- **Triton & Flash Linear Attention:** `triton-ascend==3.6.0` (from the official Triton Ascend index) and `flash-linear-attention[npu]>=0.5`
- **Vision & visualization:** `torchvision==0.25.0+cpu` (from PyTorch's CPU wheel index, matching Torch 2.10.0 / TorchNPU), `pillow`, `pycocotools`, `opencv-contrib-python`, `scikit-image`, `h5py`, `graphviz>=0.20`, `torchview>=0.2.7` (using the parent's Graphviz `dot` binary)
- **Inherited deployment tools:** `micromamba`, AMCT, ONNX tools (`/opt/onnx`), MindStudio Probe, and AIS Bench with `aclruntime` (see [model compilation and deployment](../luciole-ascend/README.md#model-compilation-and-deployment))

### Triton Ascend Constraint Overrides

To satisfy the precompiled `triton-ascend==3.6.0` wheel on Python 3.12 without modifying `/opt/image-python/base-constraints.txt`, the Dockerfile derives `/opt/image-python/peft-constraints.txt` by relaxing **only** these five auxiliary pins:

| Package | Child Pin |
| --- | --- |
| `attrs` | `24.2.0` |
| `numpy` | `1.26.4` |
| `scipy` | `1.13.1` |
| `decorator` | `5.1.1` |
| `psutil` | `6.0.0` |

Torch, TorchNPU, CANN, and every other recorded parent package remain locked and verified by `ascend-pip-check` (without `--no-deps`).

> **CANN version note:** Upstream [FLA A2 testing](https://github.com/fla-org/flash-linear-attention/blob/main/INSTALL.md) targets CANN 9.1.0, whereas this image retains CANN 9.2.0. Always verify NPU kernel execution on your target host.

## Verification & Tips

### Testing Flash Linear Attention on an NPU Host

After `src/_tests/npu-ascend.sh` passes, verify FLA forward/backward execution on NPU:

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

### Offline Editable Installs

When a project's runtime dependencies are already installed in the image, install it offline in editable mode with:

```bash
python3 -m pip install --no-index --no-deps --no-build-isolation --editable .
```

*(Standard isolated builds still require index access to fetch build dependencies.)*

## Build & Test Locally

Run from the repository root on a native ARM64 host (builds and tests local `luciole-ascend` via the `ascend_base` named context without selecting it for publication):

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

Direct Docker build (uses the **published** `luciole-ascend` parent by default; override with `--build-arg BASE_TAG=...`):

```bash
docker build -f src/ascend-peft/Dockerfile -t ascend-peft .
```

The required CPU smoke suite re-runs all parent checks, verifies every locked parent package version (except the five Triton overrides), tests Triton/FLA imports, TorchVision CPU NMS, OpenAI SDK, Graphviz/torchview rendering, `pycocotools`, TensorBoard `SummaryWriter`, and offline/isolated editable & wheel builds across `setuptools`, `setuptools-scm`, `hatchling`, and `uv_build`. See [Build Architecture](../../docs/build-architecture.md) for CI and tagging details.
