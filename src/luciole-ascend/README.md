# luciole-ascend

Kunpeng ARM64 development and model deployment image for Ascend 910B, built on `ascendai/torch-npu:2.10.0.post7-cann9.2.0-910b-ubuntu22.04-py3.12`.

> 中文文档：[README_zh.md](README_zh.md)

## Overview

| Property | Value |
| --- | --- |
| Registry | `ghcr.io/dkuav/luciole-ascend:2.10.0.post7-cann9.2.0-910b-ubuntu22.04-py3.12` |
| Platform | `linux/arm64` |
| Base image | `ascendai/torch-npu:2.10.0.post7-cann9.2.0-910b-ubuntu22.04-py3.12` (tagged, unpinned digest) |
| Default user / workdir / shell | `root` (`HOME=/root`) / `/work` / Bash (login shell: `zsh`) |
| Default SSH mode | `key-only` (`SSH_USER=root`; starts even without `authorized_keys`) |
| Mirrors | Upstream `apt` and `pip` sources |
| Smoke policy | Required (CPU-only; run `src/_tests/npu-ascend.sh` separately on an NPU host) |

## Quick Start

### Running with an NPU

Requires an ARM64 host with a compatible Ascend 910B driver and Ascend Docker Runtime (check [Huawei CANN compatibility](https://www.hiascend.com/developer/download/compatibility)):

```bash
IMAGE=ghcr.io/dkuav/luciole-ascend:2.10.0.post7-cann9.2.0-910b-ubuntu22.04-py3.12
docker pull "$IMAGE"

# Interactive shell without SSH
docker run --rm -it --runtime=ascend -e ASCEND_VISIBLE_DEVICES=0 -e SSH_MODE=disabled "$IMAGE"

# Hardware NPU verification
docker run --rm -i --runtime=ascend -e ASCEND_VISIBLE_DEVICES=0 -e SSH_MODE=disabled "$IMAGE" \
  bash -s < src/_tests/npu-ascend.sh
```

### Running with Docker Compose (SSH Enabled)

The local [docker-compose.yml](docker-compose.yml) runs the published image with `runtime: ascend`, `8 GiB` shared memory, `SYS_PTRACE` / `seccomp:unconfined` debugging support, `./mount` mounted at `/work`, `${SSH_CONFIG_DIR:-./secret}` mounted read-only at `/root/.ssh` (must already exist on the host), SSH on port `8101:22`, and `ASCEND_VISIBLE_DEVICES` defaulting to `0,1,2,3,4,5,6,7`.

From the repository root on a Linux host:

```bash
docker info --format '{{json .Runtimes}}'  # Confirm the ascend runtime is registered
sudo install -d -m 0700 src/luciole-ascend/secret
sudo install -m 0600 ~/.ssh/id_ed25519.pub src/luciole-ascend/secret/authorized_keys
# Optional: override for hosts with fewer NPUs
# export ASCEND_VISIBLE_DEVICES=0,1
mkdir -p src/luciole-ascend/configs
(umask 077 && touch src/luciole-ascend/configs/{zsh_history,bash_history})
docker compose -f src/luciole-ascend/docker-compose.yml pull
docker compose -f src/luciole-ascend/docker-compose.yml up -d
docker compose -f src/luciole-ascend/docker-compose.yml exec app npu-smi info
docker compose -f src/luciole-ascend/docker-compose.yml exec app zsh
```

Use Docker Compose 2.23.1 or later. Create the history files before the first start so Compose does not create directories at those paths. The container writes `/root/.zsh_history` and `/root/.bash_history` to `configs/zsh_history` and `configs/bash_history` in this image directory. To use a proxy, fill in the empty upper- and lowercase proxy variables in `docker-compose.yml`.

> **SSH & permissions:** `src/luciole-ascend/secret/` and `authorized_keys` must be owned by `root` with modes `0700` and `0600`. Server host keys live under `/etc/ssh/ssh_host_*` outside this mount. To use password SSH as `root`, set `SSH_MODE=password` and mount a non-empty `SSH_PASSWORD_FILE`. Only publish port 22 on trusted interfaces.

## What's Included

| Category | Details |
| --- | --- |
| Vendor stack | Python 3.12, PyTorch 2.10.0, TorchNPU 2.10.0.post7, CANN 9.2.0 (automatically sourced by login shells and the entrypoint; `HOME=/root` preserves access to root-owned CANN scripts) |
| System & dev tools | Shared dev tools (including Graphviz `dot`), `landscape-common`, CMake `4.3.2`, `micromamba` `2.10.0`, SSH, and zsh/Neovim dev shell (verified ARM64 binaries for Sheldon, zoxide, and Witr). Does not include ROS 2 or CUDA networking libraries. |
| Three Python environments | Vendor Python 3.12, `/opt/amct`, and `/opt/onnx` each include [dev/packaging tools](../_assets/ascend-python-dev-requirements.txt) (`uv`, `ty`, `ruff`, `pytest`, `setuptools`, `hatchling`, `uv_build`, etc.) and [vision packages](../_assets/ascend-vision-requirements.txt) (`opencv-contrib-python`, `scikit-image`, `h5py`), resolved against each environment's own constraints. |
| Vendor constraint guard | Preserves preinstalled vendor package versions. Dependency checks allow only three known upstream diagnostics (`mindstudio-kl 26.2.0` NumPy bound and two missing `ms-service-profiler 26.0.0` OTLP exporters); any other conflict fails the build. |

> **Micromamba:** Run `micromamba --version` to verify the checksum-pinned ARM64 binary; see the [environment creation example](../luciole-cuda-base/README.md#micromamba). For PEFT, `graphviz`, and `torchview` Python bindings, use [ascend-peft](../ascend-peft/README.md).

## Model Compilation and Deployment

### AMCT Quantization

- **AMCT ACL 9.2.0** is installed into the CANN Toolkit for ATC inline calibration (`--compression_optimize_conf` `calibration` block; requires an NPU host). See [ATC compression options](https://www.hiascend.com/document/detail/zh/CANNCommunityEdition/920beta1/devaids/atctool/docs/zh/user_guides/atc_tools/CLI_options/--compression_optimize_conf.md).
- **AMCT ONNX 0.24.1** is installed in an isolated Python 3.12 environment at `/opt/amct` with ONNX 1.18.0, ONNX Runtime 1.20.0, and custom operators ([amct-requirements.txt](amct-requirements.txt)). See [AMCT ONNX compatibility](https://www.hiascend.com/doc_center/source/en/CANNCommunityEdition/910/devaids/amct/atlasamct_16_0014.html).

Run CPU calibration and compile an INT8 OM model (use ONNX IR version ≤ 10 for ONNX Runtime 1.20; see [ORT compatibility](https://onnxruntime.ai/docs/reference/compatibility.html)):

```bash
mkdir -p output
INPUT_SHAPE='images:1,3,640,640'
amct_onnx calibration --model=model.onnx --save_path=output/model-int8 \
  --input_shape="$INPUT_SHAPE" --data_dir=calibration/images \
  --data_types=float32 --batch_num=1 &&
atc --framework=5 --model=output/model-int8_deploy_model.onnx \
  --output=output/model-int8 --soc_version=Ascend910B2 --input_shape="$INPUT_SHAPE"
```

*(Place representative preprocessed NCHW float32 batches in `calibration/images/` and adjust `INPUT_SHAPE` and `--batch_num` to match your model. Run `amct_onnx calibration --help` for all options.)*

### ONNX Tools & MindStudio Probe (`/opt/onnx`)

An isolated Python 3.12 environment at `/opt/onnx` ([onnx-requirements.txt](../_assets/onnx-requirements.txt)) provides `onnx`, `onnxruntime` (CPU), `onnxsim`, `onnxslim`, `onnxoptimizer`, `onnx-graphsurgeon`, `onnxconverter-common`, `onnxscript`, and `mindstudio-probe>=26.2.0`:

```bash
/opt/onnx/bin/python -c "import onnx; print(onnx.__version__)"
/opt/onnx/bin/msprobe --help
# Or activate in Bash:
source /opt/onnx/bin/activate
```

> **Note:** `/opt/onnx` provides MindStudio Probe for **offline** analysis. In-process precision debugging requires `msprobe`, PyTorch, and TorchNPU in the same Python environment.

### OM Inference & Benchmarking (AIS Bench)

The vendor Python 3.12 environment includes SHA-256-pinned `ais-bench` and `aclruntime` 0.0.2 wheels ([ais-bench-requirements.txt](ais-bench-requirements.txt); see the [AIS Bench guide](https://gitee.com/ascend/tools/blob/master/ais-bench_workload/tool/ais_bench/README.md)). Inside an [NPU-enabled container](#running-with-an-npu):

```bash
python3 -m ais_bench --model /work/model.om --device 0
```

## Build & Test Locally

Follow the [root build guide](../../README.md#local-build-and-smoke-tests) on a native ARM64 host:

```bash
python -m image_kit plan --target luciole-ascend/2.10.0.post7-cann9.2.0-910b-ubuntu22.04-py3.12 --output build-plan.json
revision=$(git rev-parse HEAD)
python -m image_kit bake --plan build-plan.json --owner dkuav \
  --revision "$revision" --platform linux/arm64 --mode load --output docker-bake.load.json
docker buildx bake -f docker-bake.load.json
python -m image_kit test --plan build-plan.json --owner dkuav \
  --revision "$revision" --platform linux/arm64
```

- `docker-compose.yml` is run-only (no `build` section). Direct `docker build` uses the repository root as context and pulls the tagged upstream base.
- The required CPU smoke test checks all three Python environments, AMCT ACL & ONNX calibration + `Ascend910B2` INT8 OM compilation, ONNX tools + `msprobe`, `ais_bench`, and real entrypoint root SSH login (rejecting unauthorized keys, then verifying CANN over SSH).
- See [Build Architecture](../../docs/build-architecture.md) and [Manifest Reference](../../docs/manifest-reference.md) for CI and tagging details.
