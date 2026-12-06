# luciole-cuda-dev

Interactive CUDA development image extending [luciole-cuda-base](../luciole-cuda-base/README.md) with ROS 2 Jazzy, LLVM 21, a configured zsh/Neovim developer shell, and pre-cached pre-commit environments.

> 中文文档：[README_zh.md](README_zh.md)

## Overview

| Property | Value |
| --- | --- |
| Registry | `ghcr.io/dkuav/luciole-cuda-dev:pytorch26.06-py3` |
| Platforms | `linux/amd64`, `linux/arm64` |
| Base image | [luciole-cuda-base](../luciole-cuda-base/README.md) (`pytorch26.06-py3`) |
| Default user / workdir / shell | `luciole` (`1000:1000`, passwordless `sudo`) / `/home/luciole` / `/bin/zsh` |
| Default SSH mode | `key-only` (`SSH_USER=luciole`; starts even without `authorized_keys`; root SSH disabled) |
| Smoke policy | Required (assertion failures block publication) |

## Quick Start

```bash
docker pull ghcr.io/dkuav/luciole-cuda-dev:pytorch26.06-py3
docker run --rm -it --gpus all ghcr.io/dkuav/luciole-cuda-dev:pytorch26.06-py3
```

Or run via Compose on a Docker host with NVIDIA GPU support (requests all GPUs and maps SSH `2222:22`):

```bash
cd src/luciole-cuda-dev
mkdir -p mount configs
install -d -m 700 .ssh
(umask 077 && touch configs/zsh_history configs/bash_history)
docker compose up -d
# On WSLg / X11 hosts, include the GUI overlay:
# docker compose -f docker-compose.yml -f docker-compose.wslg.yml up -d
docker compose exec -T app python -c 'import torch; assert torch.cuda.is_available(), "CUDA unavailable"; print(torch.cuda.get_device_name(0))'
docker compose exec app zsh
```

Use Docker Compose 2.23.1 or later. Give the container user (UID 1000) write access to the following host mounts. They persist after `docker compose down`.

- `./mount` is the workspace. `docker compose exec` starts in `/work`.
- `./.ssh` holds the SSH configuration. Add your public key to `./.ssh/authorized_keys` (mode `0600`). SSH sessions start in `/home/luciole`.
- `./configs/zsh_history` and `./configs/bash_history` are mounted at `~/.zsh_history` and `~/.bash_history` in the container. Run the `touch` command above before the first start so Compose does not create directories at missing file paths.

To use a proxy, fill in the empty upper- and lowercase proxy values in `docker-compose.yml`. CUDA dev uses host IPC for multiprocess training.

## What's Included

| Category | Details |
| --- | --- |
| Base stack | Inherited from [luciole-cuda-base](../luciole-cuda-base/README.md) (PyTorch/CUDA, Python dev/build/vision packages, CMake, micromamba, networking libraries, WSLg, SSH) |
| ROS 2 | Jazzy `ros-base` (checksum-verified `ros2-apt-source`), `colcon`, `rosdep`, `rosinstall-generator` |
| LLVM | LLVM 21: `clang-format`, `clang-tidy`, `lldb` |
| Developer shell | `zsh`, Oh My Zsh, Neovim + NvChad (with shared `ty` Python LSP), `starship`, `nvm`, `fzf`, `eza`, `zoxide`, `Atuin`, `Sheldon`, `Witr` (pinned binaries verified per architecture, configured for `luciole`) |
| Pre-commit | Hook environments pre-cached from the shared configuration |
| Mirrors | Built with upstream sources; persisted `apt` and `pip` mirrors switched to Aliyun after installation |

## Usage

### ROS 2 & WSLg

- **ROS 2** is not sourced automatically on shell startup. Run `load_ros` in zsh (or Bash) to source `/opt/ros/jazzy/setup.<shell>`, or source it manually.
- **WSLg / X11:** Use the optional [docker-compose.wslg.yml](docker-compose.wslg.yml) overlay (`docker compose -f docker-compose.yml -f docker-compose.wslg.yml up -d`) to mount `/tmp/.X11-unix` and `/mnt/wslg` and forward `DISPLAY`, `WAYLAND_DISPLAY`, `XDG_RUNTIME_DIR`, and `PULSE_SERVER`. The base [docker-compose.yml](docker-compose.yml) omits these mounts so it runs cleanly on headless Linux servers.

### User Identity & SSH

Container commands run as `luciole` via Dockerfile `USER` (pass `--user root` for an explicit root session). The shared entrypoint (`/usr/local/bin/docker-entrypoint`) manages `sshd` using `SSH_MODE` and `SSH_USER`:

- **Key-only login (default `SSH_MODE=key-only`):** Place your public key in `/home/luciole/.ssh/authorized_keys` (`0700` on `.ssh`, `0600` on `authorized_keys`). Missing or empty key files log a notice without blocking startup.
- **Password login:** Pass `-e SSH_MODE=password`, mount a non-empty, permission-restricted secret file, and set `SSH_PASSWORD_FILE`:

  ```bash
  docker run -dit --gpus all -p 2222:22 \
    -e SSH_MODE=password \
    -e SSH_PASSWORD_FILE=/run/secrets/ssh-password \
    -v "$HOME/.config/luciole/ssh-password:/run/secrets/ssh-password:ro" \
    ghcr.io/dkuav/luciole-cuda-dev:pytorch26.06-py3
  ssh -p 2222 luciole@localhost
  ```

- **Disable SSH:** Set `-e SSH_MODE=disabled`.
- **Root SSH:** Disabled by default (`SSH_USER=luciole`). See [luciole-cuda-base SSH notes](../luciole-cuda-base/README.md#user-identity--ssh) for root override details. Compose maps port `2222:22` without supplying credentials.

## Build & Test Locally

### Manifest / Bake Build (Recommended)

Follow the [root build guide](../../README.md#local-build-and-smoke-tests) to set up `vendor/image-kit` and uv, then run from the repository root (use `linux/arm64` on ARM64 hosts). Selecting `luciole-cuda-dev` automatically builds and tests the local `luciole-cuda-base` via the `internal_base` named context:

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

### Direct Docker / Compose Build

Direct builds pull the **published** `luciole-cuda-base` image by default:

```bash
cd src/luciole-cuda-dev
docker compose build
# Or from the repository root:
docker build -f src/luciole-cuda-dev/Dockerfile -t luciole-cuda-dev .
```

### Build Arguments

Standard builds read these values from [image.yml](image.yml); keep Dockerfile defaults in sync when updating them.

| Argument | Default | Description |
| --- | --- | --- |
| `BASE_IMAGE` | `ghcr.io/dkuav/luciole-cuda-base:${BASE_TAG}` | Direct-build fallback (overridden by Bake named context) |
| `BASE_TAG` | `pytorch26.06-py3` | Parent tag for direct Docker/Compose builds |
| `ROS_DISTRO` | `jazzy` | ROS 2 distribution |
| `ROS_TARGET` | `ros-base` | ROS 2 metapackage target |
| `USERNAME` | `luciole` | Managed account (must match `luciole-cuda-base`) |

See [Build Architecture](../../docs/build-architecture.md) and [Manifest Reference](../../docs/manifest-reference.md) for CI, tagging, and release conventions.
