# ascend-atc

ARM64 Ascend model conversion and INT8 quantization image based on Huawei CANN `8.5.0-910b-ubuntu22.04-py3.11`, supporting `Ascend910B2` and `Ascend310B4` via ATC, AMCT ONNX/ACL, ONNX tools, MindStudio Probe, and AIS Bench.

> 中文文档：[README_zh.md](README_zh.md)

## Overview

| Property | Value |
| --- | --- |
| Registry | `ghcr.io/dkuav/ascend-atc:8.5.0-910b-ubuntu22.04-py3.11` |
| Platform | `linux/arm64` |
| Base image | `quay.io/ascend/cann:8.5.0-910b-ubuntu22.04-py3.11` (digest-pinned in `image.yml`) |
| Default user / workdir / shell | `root` (`HOME=/root`) / `/work` / Bash (CANN automatically loaded; `zsh -l` available) |
| Default SSH mode | `key-only` (`SSH_USER=root`; starts even without `authorized_keys`) |
| Smoke policy | Required (CPU-only; compiles FP and INT8 OM for `Ascend910B2` and `Ascend310B4`) |

The image includes Bubblewrap, libseccomp, and a separate Ubuntu 24.04 C++/OpenCV callback rootfs at `/opt/atc-submission-rootfs`. ATC Tools adds its versioned AIP SDK and application wheel when assembling the deployment image.

The Ubuntu 22.04 runtime (`/usr/local`) and callback rootfs (`/usr`) each provide a native OpenCV 4.9.0 shared build of `core`, `imgproc` and `imgcodecs`. Use `find_package(OpenCV 4.9.0 EXACT CONFIG REQUIRED COMPONENTS core imgproc imgcodecs)` and rebuild each SDK in its target environment. All three Python environments use `opencv-contrib-python==4.9.0.80` with NumPy 1.x.

## Quick Start

Pull (or build locally) and mount a writable workspace containing your `model.onnx` and calibration data:

```bash
IMAGE=ghcr.io/dkuav/ascend-atc:8.5.0-910b-ubuntu22.04-py3.11
docker pull "$IMAGE"
mkdir -p work

# Offline interactive Bash session (or append `zsh -l` for interactive zsh)
docker run --pull=never --rm -it --network=none -e SSH_MODE=disabled \
  --mount "type=bind,source=$PWD/work,target=/work" "$IMAGE"
```

> **Air-gapped transfer:** Export with `docker save -o ascend-atc.tar "$IMAGE"` and import on an offline ARM64 host with `docker load -i ascend-atc.tar`.

### Running with Docker Compose

For a long-running CPU conversion workspace with loopback SSH (`127.0.0.1:8101:22`), use the local [docker-compose.yml](docker-compose.yml) (mounts `./work` at `/work` and `${SSH_CONFIG_DIR:-./secret}` read-only at `/root/.ssh`):

```bash
mkdir -p src/ascend-atc/work
sudo install -d -o root -g root -m 0700 src/ascend-atc/secret
# Optional: add your public key to enable SSH login
# sudo install -o root -g root -m 0600 "$HOME/.ssh/id_ed25519.pub" src/ascend-atc/secret/authorized_keys
mkdir -p src/ascend-atc/configs
(umask 077 && touch src/ascend-atc/configs/{zsh_history,bash_history})
docker compose -f src/ascend-atc/docker-compose.yml up -d
```

Use Docker Compose 2.23.1 or later. Create the history files before the first start so Compose does not create directories at those paths. The container writes `/root/.zsh_history` and `/root/.bash_history` to `configs/zsh_history` and `configs/bash_history` in this image directory. To use a proxy, fill in the empty upper- and lowercase proxy variables in `docker-compose.yml`.

## What's Included

Three isolated Python 3.11 environments keep vendor ATC, AMCT ONNX, and modern ONNX/service tooling free of dependency conflicts:

| Environment | Path | Key Contents |
| --- | --- | --- |
| Vendor Python 3.11 | System `python3.11` | ATC compiler dependencies ([CANN guide](https://www.hiascend.com/doc_center/source/en/CANNCommunityEdition/850/softwareinst/instg/instg_0054.html)), SHA-256-pinned `ais-bench` & `aclruntime 0.0.2`, `uv`/`uvx`/`ty` on `PATH`, data tools (`ipython`, `pandas`, `polars`, `matplotlib`, `seaborn`, Excel readers), [dev/packaging](../_assets/ascend-python-dev-requirements.txt) & [vision](../_assets/ascend-vision-requirements.txt) tools ([atc-requirements.txt](atc-requirements.txt)) |
| AMCT ONNX | `/opt/amct` | AMCT ONNX `0.23.2`, ONNX `1.14.0`, ONNX Runtime `1.16.0`, custom operators ([AMCT 8.5.0 compatibility](https://www.hiascend.com/doc_center/source/en/CANNCommunityEdition/850/devaids/amct/atlasamct_16_0017.html)), dev & vision tools (`amct_onnx` ignores Toolkit `PYTHONPATH`) |
| ONNX & Service Tools | `/opt/onnx` | [ONNX tools](../_assets/onnx-requirements.txt) (`onnx`, `onnxruntime` CPU, `onnxsim`, `onnxslim`, `onnxoptimizer`, `onnx-graphsurgeon`, `onnxconverter-common`, `onnxscript`, `mindstudio-probe`), FastAPI, Uvicorn, SQLite (WAL), dev & vision tools |

- **Ascend310B4 support:** Checksum-pinned 310B operator package from CANN `8.5.T63` installed into the CANN `8.5.0` Toolkit.
- **AMCT ACL 8.5.0:** Installed into the CANN Toolkit for ATC inline calibration (`--compression_optimize_conf`; requires an NPU host; see [ATC compression docs](https://www.hiascend.com/doc_center/source/en/canncommercial/850/devaids/atctool/atlasatcparam_16_0059.html)).
- **Developer tools:** Shared shell and CLI toolset (`zsh` + Oh My Zsh, Neovim + NvChad, `tmux`, `ripgrep`, `clangd`, `fzf`, `eza`, `starship`, `sheldon`, `zoxide`, `witr`, `micromamba`).

## Workflows

### 1. Convert a Floating-Point Baseline (`Ascend910B2` / `Ascend310B4`)

Inside the container, set `SOC` to your target SoC ([ATC 8.5.0 SoC options](https://www.hiascend.com/doc_center/source/en/CANNCommunityEdition/850/devaids/atctool/atlasatcparam_16_0036.html)) and `INPUT_SHAPE` to your model's fixed inputs:

```bash
SOC=Ascend910B2        # or Ascend310B4
INPUT_SHAPE='images:1,3,640,640'
mkdir -p output
atc --framework=5 --model=model.onnx --output=output/model-fp \
  --soc_version="$SOC" --input_shape="$INPUT_SHAPE"
```

### 2. CPU INT8 Calibration (AMCT ONNX) & OM Compilation

1. Export representative preprocessed batches as contiguous little-endian raw `.bin` files under `calibration/images/` (from `.npy`: `np.ascontiguousarray(np.load(path), dtype="<f4").tofile(output_path)`). For multi-input models, use one directory per input with matching zero-padded filenames and semicolon-separated AMCT options in the same order.
2. Copy the [calibration template](calibration.cfg) and edit `batch_num` (AMCT reads files lexicographically) and optional `skip_layers` ([AMCT calibration options](https://www.hiascend.com/document/detail/en/canncommercial/850/devaids/amct/atlasamct_16_0337.html)):

```bash
cp /opt/ascend-atc/calibration.cfg quant.cfg
# Edit quant.cfg to match your calibration set before running AMCT.
amct_onnx calibration --model=model.onnx --save_path=output/model-int8 \
  --input_shape="$INPUT_SHAPE" --data_dir=calibration/images \
  --data_types=float32 --calibration_config=quant.cfg &&
atc --framework=5 --model=output/model-int8_deploy_model.onnx \
  --output=output/model-int8 --soc_version="$SOC" --input_shape="$INPUT_SHAPE"
```

AMCT writes both `output/model-int8_fake_quant_model.onnx` (CPU accuracy simulation) and `output/model-int8_deploy_model.onnx` (input to ATC). Validate the compiled `output/model-int8.om` against the FP baseline on target hardware (`Ascend910B2` or `Ascend310B4`).

### 3. ONNX Tools & MindStudio Probe (`/opt/onnx`)

The image provides `onnx-python`, `msprobe`, `onnxsim`, and `onnxslim` directly on `PATH`, and patches `/opt/onnx/bin/*` Python console scripts with `-E` so they ignore CANN's `PYTHONPATH` automatically:

```bash
onnx-python -c 'import onnx; print(onnx.__version__)'
onnxsim model.onnx model-simplified.onnx
msprobe --help
```

*(If invoking `/opt/onnx/bin/python` directly, pass `-E` to ignore CANN's `PYTHONPATH`. Uses ONNX Runtime's CPU execution provider and MindStudio Probe's offline tools.)*

### 4. OM Benchmarking (AIS Bench)

On an ARM64 host with Ascend Docker Runtime and a CANN 8.5.0-compatible driver ([AIS Bench guide](https://gitee.com/ascend/tools/blob/master/ais-bench_workload/tool/ais_bench/README.md)):

```bash
docker run --pull=never --rm --runtime=ascend -e ASCEND_VISIBLE_DEVICES=0 -e SSH_MODE=disabled \
  --mount "type=bind,source=$PWD/work,target=/work" "$IMAGE" \
  python3.11 -m ais_bench --model /work/output/model-int8.om --device 0
```

### 5. SSH Access

The entrypoint initializes CANN and starts `sshd` in `key-only` mode for `SSH_USER` (`root` by default). To connect over loopback:

```bash
sudo install -d -m 0700 "$PWD/ssh"
sudo install -m 0600 "$HOME/.ssh/id_ed25519.pub" "$PWD/ssh/authorized_keys"
docker run --pull=never --rm -d -p 127.0.0.1:2222:22 \
  --mount "type=bind,source=$PWD/ssh,target=/root/.ssh,readonly" \
  --mount "type=bind,source=$PWD/work,target=/work" "$IMAGE" sleep infinity
ssh -p 2222 root@127.0.0.1
```

Set `-e SSH_MODE=disabled` to skip `sshd`.

## Build & Test Locally

Build and run the required smoke test on an online native ARM64 host following the [root build guide](../../README.md#local-build-and-smoke-tests) with target `ascend-atc/8.5.0-910b-ubuntu22.04-py3.11` and platform `linux/arm64`, or run a direct Docker build from the repository root:

```bash
docker build --platform linux/arm64 -f src/ascend-atc/Dockerfile \
  -t ascend-atc:8.5.0-910b-ubuntu22.04-py3.11 .
```

The required CPU smoke test checks AMCT ACL, compiles FP and INT8 OM files for both `Ascend910B2` and `Ascend310B4`, verifies Python tools across all three environments, checks `msprobe` and ONNX CPU execution, checks `ais_bench`, tests interactive `zsh`, and validates root SSH login with CANN loaded.
