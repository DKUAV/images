# luciole-cuda-base

Shared NVIDIA PyTorch/CUDA base image with system tools, GUI/WSLg dependencies, Python packages, CMake, micromamba, networking libraries, and a preconfigured `luciole` account.

> 中文文档：[README_zh.md](README_zh.md)

## Overview

| Property | Value |
| --- | --- |
| Registry | `ghcr.io/dkuav/luciole-cuda-base:pytorch26.06-py3` |
| Platforms | `linux/amd64`, `linux/arm64` |
| Base image | `nvcr.io/nvidia/pytorch:26.06-py3` |
| Default user / command | `root` / `/bin/bash` (preconfigured `luciole` user: UID/GID `1000`, passwordless `sudo`) |
| Default SSH mode | `key-only` (`DEFAULT_USER=luciole`; starts even without `authorized_keys`; root SSH disabled) |
| Smoke policy | Advisory (assertion failures reported without blocking publication) |

## Quick Start

```bash
docker pull ghcr.io/dkuav/luciole-cuda-base:pytorch26.06-py3
docker run --rm -it --gpus all ghcr.io/dkuav/luciole-cuda-base:pytorch26.06-py3
```

## What's Included

| Category | Details |
| --- | --- |
| Base stack | `nvcr.io/nvidia/pytorch:26.06-py3` (Python, PyTorch, and CUDA provided upstream) |
| System & build tools | `vim`, `git`/`git-lfs`, `tmux`, `ripgrep`, `fd`, `bat`, `ffmpeg`, `landscape-common`, `gosu`, `sudo`, GCC, Ninja, GDB, CMake `4.3.2` |
| Python packages | Shared [dev requirements](../../vendor/image-kit/assets/python-dev-requirements.txt) (`uv`, `ty`, `ruff`, `setuptools`, `setuptools-scm`, `hatchling`, `hatch-vcs`, `editables`, `uv_build`, `wheel`, `packaging`) + CUDA OpenCV/vision packages via [luciole-cuda-pip-packages.sh](../_scripts/python/luciole-cuda-pip-packages.sh); retains `numpy<2.0.0` |
| Conda environments | `micromamba` `2.10.0` (checksum-verified per architecture) |
| Networking libraries | `libdatachannel` `v0.24.5`, `rpclib` `v2.3.0`, `iceoryx` `v2.0.8` |
| GUI / WSLg | WSLg dependencies, D-Bus, CJK fonts, Mesa, PulseAudio |
| OpenCV | apt `libopencv-dev` + pip packages (`opencv.sh` is currently disabled; NVIDIA's bundled OpenCV is not quarantined) |
| Mirrors | Canonical Azure archive (`amd64`) / Ubuntu Ports (`arm64`) over HTTPS (30s timeout, 3 retries); upstream PyPI. Derived dev/runtime images switch to Aliyun. |
| Defaults | `EDITOR=vim`, `VISUAL=vim`, `TZ=Asia/Shanghai`, upstream working directory |

## Usage

### Micromamba

Use `micromamba` to create isolated Conda environments without disturbing the base Python stack:

```bash
micromamba --version
micromamba create -y -p "$HOME/envs/tools" -c conda-forge python=3.11
micromamba run -p "$HOME/envs/tools" python --version
```

### User Identity & SSH

The Dockerfile `USER` controls container command identity (even if `ENTRYPOINT` is overridden), while the shared entrypoint (`/usr/local/bin/docker-entrypoint`) manages `sshd` based on `SSH_MODE` and `DEFAULT_USER` (`APP_USER` is descriptive metadata only).

- **Key-only login (default `SSH_MODE=key-only`):** Add your public key to `/home/luciole/.ssh/authorized_keys` (via `docker exec` or a host mount; use `0700` for `.ssh` and `0600` for `authorized_keys`). If `authorized_keys` is missing or empty, the container logs a notice and still starts.
- **Password login:** The `luciole` account starts locked with no baked-in password. Pass `-e SSH_MODE=password`, mount a non-empty secret file with restricted permissions, and point `SSH_PASSWORD_FILE` to it:

  ```bash
  docker run -dit --gpus all -p 2222:22 \
    -e SSH_MODE=password \
    -e SSH_PASSWORD_FILE=/run/secrets/ssh-password \
    -v "$HOME/.config/luciole/ssh-password:/run/secrets/ssh-password:ro" \
    ghcr.io/dkuav/luciole-cuda-base:pytorch26.06-py3
  ssh -p 2222 luciole@localhost
  ```

- **Disable SSH:** Pass `-e SSH_MODE=disabled` when SSH is not needed.
- **Root SSH:** Disabled by default (`DEFAULT_USER=luciole`). Setting `DEFAULT_USER=root` allows root SSH (`/root/.ssh/authorized_keys` in `key-only` mode, or a required non-empty `SSH_PASSWORD_FILE` in `password` mode). Only publish port 22 on trusted interfaces.

## Build & Test Locally

### Manifest / Bake Build (Recommended)

Initialize the `vendor/image-kit` submodule and Python tooling as described in the [root guide](../../README.md#local-build-and-smoke-tests), then run from the repository root (use `linux/arm64` on ARM64 hosts):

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

### Direct Docker / Compose Build

`docker-compose.yml` for the base image is build-only:

```bash
cd src/luciole-cuda-base
docker compose build
# Or from the repository root:
docker build -f src/luciole-cuda-base/Dockerfile -t luciole-cuda-base .
```

### Build Arguments

Standard builds read these values from [image.yml](image.yml); keep Dockerfile defaults in sync when updating them.

| Argument | Default | Description |
| --- | --- | --- |
| `BASE_IMAGE` | `nvcr.io/nvidia/pytorch:26.06-py3` | Upstream base image (optional manifest digest pin) |
| `TZ` | `Asia/Shanghai` | Container timezone |
| `SYSTEM_UPGRADE` | `true` | Upgrade installed apt packages during base setup |
| `CMAKE_VERSION` | `4.3.2` | CMake version |
| `MICROMAMBA_VERSION` | `2.10.0-0` | Micromamba release tag |
| `MICROMAMBA_SHA256_AMD64` / `_ARM64` | Pinned in `image.yml` | Binary SHA-256 checksums per architecture |
| `LIBDATACHANNEL_VERSION` | `v0.24.5` | `libdatachannel` release |
| `RPCLIB_VERSION` | `v2.3.0` | `rpclib` release |
| `ICEORYX_VERSION` | `v2.0.8` | `iceoryx` release |
| `USERNAME` | `luciole` | Managed non-root account (must match child images) |
| `USER_UID` / `USER_GID` | `1000` / `1000` | Account UID and GID |
| `USER_GROUPS` | *(empty)* | Comma-separated existing supplementary groups (must be empty for `root`) |

## Known Upstream Notes

- **OpenCV:** `opencv.sh` is disabled, so NVIDIA's bundled OpenCV is not quarantined and `find_package(OpenCV)` is not guaranteed to resolve to apt. The advisory smoke test checks that CMake resolves an apt-owned OpenCV config with matching CMake, header, and runtime versions, and checks Python `cv2` import separately.
- **Historical diagnostics:** See [OpenCV Status](../../docs/opencv-status.md) and [Linker Diagnostics](../../docs/ld-cache-notes.md) for past investigation records (no HPC-X fixup step is currently applied in this Dockerfile).
- **Architecture & tagging:** See [Build Architecture](../../docs/build-architecture.md) and [Manifest Reference](../../docs/manifest-reference.md).
