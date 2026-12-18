# DKUAV Images

Container images for the DKUAV / Luciole stack. Published images use `ghcr.io/dkuav/<image>`.

> 中文文档：[README_zh.md](README_zh.md)

## Available Images

```mermaid
graph TD
  N["NVIDIA PyTorch 26.06-py3"] --> B["luciole-cuda-base"]
  B --> D["luciole-cuda-dev"]
  B --> R["luciole-cuda-runtime"]
  CUDA129["NVIDIA CUDA 12.9.2 / Ubuntu 20.04"] --> TRT["luciole-tensorrt-dev"]
  FOCAL["Ubuntu 20.04"] --> CPU["luciole-cross-dev:cpu-ubuntu20.04"]
  CPU --> CANNDEV["luciole-cross-dev:cann8.5.0-310b-ubuntu20.04"]
  A["Ascend TorchNPU 2.10.0.post7"] --> NPU["luciole-ascend"]
  NPU --> PEFT["ascend-peft"]
  PEFT --> INFER["ascend-torch-infer-server"]
  CANN["Ascend CANN 8.5.0"] --> ATC["ascend-atc"]
  EULER["openEuler 22.03"] --> NATIVE["luciole-euler"]
```

### CUDA Family (`linux/amd64`, `linux/arm64`)

| Image | Best For | Key Additions | Smoke Policy |
| --- | --- | --- | --- |
| [luciole-cuda-base](src/luciole-cuda-base/README.md) | Custom CUDA derivatives | PyTorch 26.06 / CUDA, CMake, micromamba, Python dev/vision packages, networking libs, WSLg, SSH | Advisory |
| [luciole-cuda-dev](src/luciole-cuda-dev/README.md) | Interactive development | Base + ROS 2 Jazzy, LLVM 21, zsh/Neovim dev shell, pre-cached pre-commit hooks | Required |
| [luciole-cuda-runtime](src/luciole-cuda-runtime/README.md) | Deployment / CI runners | Base + ROS 2 Jazzy (inherits base build tools; omits dev shell and LLVM) | Required |

> **Notes:** `luciole-cuda-runtime` inherits the base toolchain and is not a minimal CUDA runtime image. `luciole-cuda-dev` and `luciole-cuda-runtime` switch persisted `apt` and `pip` mirrors to Aliyun after installation; `luciole-cuda-base` keeps upstream sources.

### TensorRT Development (`linux/amd64`)

[luciole-tensorrt-dev](src/luciole-tensorrt-dev/README.md) includes TensorRT 10.13.0, CPU ONNX Runtime, an ARM64 toolchain, and CANN 8.5.0 x86 ATC for Ascend 310B. The smoke test is required.

### Cross-Compilation Development (`linux/amd64`)

[luciole-cross-dev](src/luciole-cross-dev/README.md) publishes two tags from one build graph. `cpu-ubuntu20.04` provides the developer environment, CPU ONNX Runtime, native OpenCV, and the Focal ARM64 SDK. Both variants include Ubuntu 22.04 and openEuler 22.03 LTS SP4 ARM64 SDKs and a Bionic ARM64 SDK with GCC 8.4 and 7.5, a shared glibc 2.27 sysroot, OpenCV, and GoogleTest. `cann8.5.0-310b-ubuntu20.04` inherits the CPU variant and adds CANN 8.5.0 x86 ATC, 310B operators, and ARM64 AscendCL linker inputs. Both variants require smoke tests.

### Ascend Family (`linux/arm64`)

| Image | Best For | Key Additions | Smoke Policy |
| --- | --- | --- | --- |
| [luciole-ascend](src/luciole-ascend/README.md) | Ascend 910B development & deployment | TorchNPU 2.10.0.post7, CANN 9.2.0, dev shell, micromamba, AMCT, ONNX tools, MindStudio Probe, AIS Bench | Required |
| [ascend-peft](src/ascend-peft/README.md) | Fine-tuning & model visualization | `luciole-ascend` + PEFT, Transformers, Triton Ascend, Flash Linear Attention, Graphviz/torchview, pycocotools, TensorBoard | Required |
| [ascend-torch-infer-server](src/ascend-torch-infer-server/README.md) | Inference API services | `ascend-peft` + Flask, Flask-CORS, MinIO Python SDK | Required |
| [ascend-atc](src/ascend-atc/README.md) | Model conversion & INT8 quantization | CANN 8.5.0 ATC (`Ascend910B2` / `Ascend310B4`), AMCT ONNX & ACL, ONNX tools, MindStudio Probe, AIS Bench, dev tools | Required |
| [luciole-euler](src/luciole-euler/README.md) | Native ARM64 development and OM inference | openEuler 22.03, CANN 8.5.0 (910B3), AscendCL, Python ACL, AMCT, ONNX, OpenCV 4.9.0 + contrib, Qt 5 | Required |

> **Notes:** All Ascend images keep upstream package sources. `luciole-ascend` follows a tagged upstream base without a pinned digest; `ascend-atc` pins its CANN 8.5.0 base by digest. Run hardware verification (`src/_tests/npu-ascend.sh`) separately on an NPU host.

## Quick Start

Pull and start an interactive CUDA development container:

```bash
docker pull ghcr.io/dkuav/luciole-cuda-dev:pytorch26.06-py3
docker run --rm -it --gpus all ghcr.io/dkuav/luciole-cuda-dev:pytorch26.06-py3
```

### Default Users & SSH Behavior

All images use a shared entrypoint that starts `sshd` according to `SSH_MODE` before executing the container command as the Dockerfile `USER`.

| Image Family | Default User | Home / Workdir | Default `SSH_MODE` | Notes |
| --- | --- | --- | --- | --- |
| `luciole-cuda-base` | `root` | Upstream default | `key-only` (`SSH_USER=luciole`) | Starts even without `authorized_keys`; add a public key to `/home/luciole/.ssh/authorized_keys`, or pass `SSH_MODE=password` + `SSH_PASSWORD_FILE`. |
| `luciole-cuda-dev` / `runtime` | `luciole` (1000:1000) | `/home/luciole` | `key-only` (`SSH_USER=luciole`) | Root SSH disabled by default. |
| `luciole-euler` | `luciole` (1000:1000) | `/home/luciole`, `/work` | `key-only` (`SSH_USER=luciole`) | Passwordless sudo and membership in `HwHiAiUser`. |
| Other Ascend images | `root` | `/root`, `/work` | `key-only` (`SSH_USER=root`) | Starts even without `authorized_keys`; add a public key before connecting. Root password SSH requires `SSH_MODE=password` + `SSH_PASSWORD_FILE`. |

Set `-e SSH_MODE=disabled` when you do not need SSH. See each image's README for ready-to-use `docker run` and `docker compose` examples.

## Local Build and Smoke Tests

### Prerequisites

- Git, Docker Engine with Buildx, Python 3.11+, and [uv](https://docs.astral.sh/uv/)
- Native host architecture (`linux/amd64` or `linux/arm64`; QEMU cross-builds are not used)

### 1. Initialize Submodule & Tooling

This repository uses the commit-pinned `vendor/image-kit` submodule (schema v2) for build planning, Bake rendering, and smoke tests, while `tools/` enforces Luciole-specific repository policies.

```bash
git submodule update --init --recursive
uv sync --locked --extra dev
source .venv/bin/activate
```

*(On PowerShell, activate with `.venv\Scripts\Activate.ps1` and set `$revision = git rev-parse HEAD`.)*

Optional — enable repository pre-commit hooks (basic file checks, Ruff, and ty):

```bash
uv run --no-sync pre-commit install
uv run --no-sync pre-commit run --all-files
```

*(Hooks skip `vendor/`; run `vendor/image-kit` hooks inside the submodule separately.)*

### 2. Validate, Build, and Test an Image

Run these commands from the repository root (`image-kit build` automatically detects the host platform, Git revision, and repository owner):

```bash
# Static validation (schema v2 + Luciole repository policies)
python -m tools.check_repository
image-kit list

# Plan, build (including local parent dependencies), and run native smoke tests
image-kit build luciole-cuda-dev
# Useful options: --dry-run (preview targets without Docker), --no-test, --all, --platform linux/arm64
```

You can also invoke the underlying CI pipeline stages directly (for inspecting generated `build-plan.json` / `docker-bake.load.json` files or running Git-diff selection with `plan --base <sha> --head <sha>`):

```bash
image-kit plan --target luciole-cuda-dev/pytorch26.06-py3 --output build-plan.json
revision=$(git rev-parse HEAD)
image-kit bake --plan build-plan.json --owner dkuav \
  --repository dkuav/images --revision "$revision" --platform linux/amd64 \
  --mode load --output docker-bake.load.json
docker buildx bake --file docker-bake.load.json
image-kit test --plan build-plan.json --owner dkuav \
  --revision "$revision" --platform linux/amd64
```

- Selecting a child image automatically builds and tests its local parent(s) without marking them for publication.
- Generated `build-plan.json` and `docker-bake.*.json` files are ignored by Git.

### Direct Docker / Compose Builds (CUDA Only)

You can still build CUDA images directly, which pulls the **published** base image by default:

```bash
cd src/luciole-cuda-dev
docker compose build
# Or from the repository root:
docker build -f src/luciole-cuda-dev/Dockerfile -t luciole-cuda-dev .
```

Use the manifest/Bake workflow above whenever you need to test unpushed changes in a parent image. Ascend Compose files are run-only; see [Running with an NPU](src/luciole-ascend/README.md#running-with-an-npu).

## CI, Tagging, and Releases

Each image directory contains an `image.yml` manifest declaring its base, platforms, build arguments, copied inputs, and smoke tests.

```mermaid
graph LR
  P["Validate + Plan"] --> A["amd64 CUDA: Build + Smoke"]
  P --> B["arm64 CUDA: Build + Smoke"]
  P --> C["arm64 Ascend: Build + Smoke"]
  A --> X["Publish Digests"]
  B --> Y["Publish Digests"]
  C --> Y
  X --> M["Verify All Platforms + Merge Tags"]
  Y --> M
```

### Tag Conventions

| Channel / Purpose | Format | Policy |
| --- | --- | --- |
| Variant channel | `<variant>` | Advances only after a verified `main` publication. |
| Immutable build | `<variant>-<sha12>-<run-id>-<attempt>` | Never overwritten with different content. |
| Formal release | `<variant>-vMAJOR.MINOR.PATCH` | Promoted from a verified `main` receipt without rebuilding. |

Legacy global aliases (`latest`, `main`, bare SHA) are no longer updated; historical tags remain available. Pin a digest when you need an immutable artifact, as tag-following upstream bases can change between builds.

### Pipeline Rules

- **Pull Requests:** Build and smoke-test affected images and their dependencies on native amd64/arm64 runners without registry login, pushes, or cache writes. Documentation-only PRs run static validation and skip builds.
- **Change Detection:** Shared scripts, assets, and smoke inputs trigger all affected consumers and downstream images. README/Compose edits skip builds; tooling, schema, workflow, `.gitmodules`, or `vendor/image-kit` pin updates rebuild all images.
- **Smoke Gates:** `luciole-cuda-base` assertion failures are advisory (reported only); all other images are required and block publication. Build, Docker, and missing-script errors always fail.
- **Verification Before Merge:** After exporting digests, CI pulls the immutable published images and re-runs native smoke tests (`test --metadata`) before merging multi-arch tags.

## Adding or Modifying an Image

1. Create a lowercase, hyphenated directory under `src/<image>/` with a `Dockerfile`, `image.yml`, optional `docker-compose.yml`, and cross-linked `README.md` / `README_zh.md`.
2. Declare the base, platforms, build arguments, and smoke tests in `image.yml` (non-`--from` `COPY` inputs from `Dockerfile` and `tests[].library` are tracked automatically; no CI workflow edits needed).
3. Keep independent shared scripts in adjacent `COPY + RUN` pairs; place smoke scripts under `src/_tests/` and declare `_lib.sh` in `library` (add any extra sourced test helpers under `tests[].inputs`).
4. Verify locally from the repository root:

```bash
python -m image_kit validate
python -m tools.check_repository
python -m pytest
python -m pytest --basetemp=.pytest-temp/image-kit vendor/image-kit/tests
```

Then run native builds and smoke tests for affected platforms. Commit and publish any `vendor/image-kit` changes before updating the submodule pin here.

## Documentation

Documents under `docs/` are maintained in English; root and image READMEs are bilingual.

- [Build Architecture](docs/build-architecture.md) — Native worker graph, caching, smoke verification, and digest publication pipeline.
- [Manifest Reference](docs/manifest-reference.md) — Schema v2 conventions, Luciole policy checks, and common CLI workflows.
- [Image-Kit v2 Migration](docs/image-kit-migration.md) — Summary of the transition to unified `image-kit` 0.2.
- [OpenCV Status (Historical)](docs/opencv-status.md) & [Linker Diagnostics (Historical)](docs/ld-cache-notes.md) — Past diagnostic evidence from earlier NVIDIA base images (`opencv.sh` is currently disabled; CUDA base smoke verifies an apt-owned CMake OpenCV with matching compile/runtime versions).
- [Publish Workflow](.github/workflows/publish-images.yml) — GitHub Actions CI/CD definition.
