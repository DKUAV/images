# ascend-torch-infer-server

ARM64 Ascend 910B inference server base image derived from [ascend-peft](../ascend-peft/README.md), adding Flask, Flask-CORS, and the MinIO Python SDK.

> 中文文档：[README_zh.md](README_zh.md)

## Overview

| Property | Value |
| --- | --- |
| Registry | `ghcr.io/dkuav/ascend-torch-infer-server:2.10.0.post7-cann9.2.0-910b-ubuntu22.04-py3.12` |
| Platform | `linux/arm64` |
| Base image | [ascend-peft](../ascend-peft/README.md) (`2.10.0.post7-cann9.2.0-910b-ubuntu22.04-py3.12`) |
| Default user / workdir / shell | `root` (`HOME=/root`) / `/work` / Bash (inherited) |
| Default SSH mode | `key-only` (`SSH_USER=root`, inherited) |
| Smoke policy | Required (CPU-only; run NPU & service integration checks separately on an NPU host) |

## Quick Start

Requires an ARM64 host with Ascend 910B driver and Ascend Docker Runtime (see [Ascend runtime guide](../luciole-ascend/README.md#running-with-an-npu)). Supply your application code and startup command when running in production (MinIO object storage runs separately):

```bash
IMAGE=ghcr.io/dkuav/ascend-torch-infer-server:2.10.0.post7-cann9.2.0-910b-ubuntu22.04-py3.12
docker pull "$IMAGE"

# Interactive shell without SSH
docker run --rm -it --runtime=ascend -e ASCEND_VISIBLE_DEVICES=0 -e SSH_MODE=disabled "$IMAGE"

# Hardware NPU verification
docker run --rm -i --runtime=ascend -e ASCEND_VISIBLE_DEVICES=0 -e SSH_MODE=disabled "$IMAGE" \
  bash -s < src/_tests/npu-ascend.sh
```

### Running with Docker Compose

The local [docker-compose.yml](docker-compose.yml) runs the published image with `runtime: ascend`, SSH on port `8101:22`, `./mount` at `/work`, eight default visible NPUs, and mounts `${SSH_CONFIG_DIR:-./secret}` read-only at `/root/.ssh`:

```bash
export SSH_CONFIG_DIR=/srv/ascend-infer/ssh
export ASCEND_VISIBLE_DEVICES=0
sudo install -d -o root -g root -m 0700 "$SSH_CONFIG_DIR"
# Optional: add your public key to enable SSH login
# sudo install -o root -g root -m 0600 "$HOME/.ssh/id_ed25519.pub" "$SSH_CONFIG_DIR/authorized_keys"
mkdir -p src/ascend-torch-infer-server/configs
(umask 077 && touch src/ascend-torch-infer-server/configs/{zsh_history,bash_history})
docker compose -f src/ascend-torch-infer-server/docker-compose.yml up -d
```

Use Docker Compose 2.23.1 or later. Create the history files before the first start so Compose does not create directories at those paths. The container writes `/root/.zsh_history` and `/root/.bash_history` to `configs/zsh_history` and `configs/bash_history` in this image directory. To use a proxy, fill in the empty upper- and lowercase proxy variables in `docker-compose.yml`.

## What's Included

- **Inference API additions ([requirements.txt](requirements.txt)):** `flask`, `flask-cors`, and `minio` (MinIO Python SDK).
- **Inherited stack:** Full [ascend-peft](../ascend-peft/README.md) stack (PyTorch/TorchNPU, PEFT, Transformers, Triton Ascend, FLA, `pycocotools`, TensorBoard, Graphviz/torchview) plus [luciole-ascend](../luciole-ascend/README.md#model-compilation-and-deployment) deployment tools (`micromamba`, AMCT, `/opt/onnx`, MindStudio Probe, AIS Bench).
- **Dependency snapshot protection:** Before installing, the Dockerfile snapshots all parent package versions to `/opt/image-python/infer-server-constraints.txt` and constrains `pip` to it (preserving the PEFT stack and Triton pins without modifying the base constraints), followed by `ascend-pip-check`.

## Build & Test Locally

Run from the repository root on a native ARM64 host (builds and tests local `luciole-ascend` and `ascend-peft` via the `ascend_peft` named context without selecting them for publication):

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

Direct Docker build (uses the **published** `ascend-peft` parent by default; override with `--build-arg BASE_TAG=...`):

```bash
docker build -f src/ascend-torch-infer-server/Dockerfile -t ascend-torch-infer-server .
```

The required CPU smoke suite re-runs both ancestors' checks, verifies every inherited package version against the snapshot, tests the Flask CLI, checks JSON/CORS responses via Flask's test client, and initializes a MinIO client offline. See [Build Architecture](../../docs/build-architecture.md) for CI and tagging details.
