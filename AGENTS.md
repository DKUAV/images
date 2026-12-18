# DKUAV Images — Agent Instructions

## Build contracts

- Images are published as `ghcr.io/dkuav/<YAML-name>`. Keep lowercase hyphenated names.
- `src/<image>/image.yml` is the source of truth for build configuration, platforms, base dependencies, copied inputs and smoke policy. There is no central dependency map or handwritten image matrix.
- YAML declares configuration; Dockerfiles declare installation order; `vendor/image-kit/scripts` implements shared capabilities and `src/_scripts` supplies Luciole extensions; `image-kit` validates and plans builds and emits Buildx Bake graphs; `tools/` retains consumer policy checks and compatibility imports.
- Initialize the commit-pinned public `vendor/image-kit` submodule with `git submodule update --init --recursive` before validation/builds. Cross-repository reusable capabilities and assets belong to the component; Luciole extensions remain local. Use image-kit 0.2 schema/plan v2 and one shared CLI. YAML names are unique publication/dependency identifiers and need not match directory names. Keep account, Dockerfile and documentation checks in `tools/check_repository.py`. Publish component changes before committing a consumer pin update. CI must not follow a moving component branch.
- Group component scripts under `system`, `dev`, `python`, `libraries`, and `integrations`; prefix platform-specific scripts with their platform name.
- Each manifest declares a published name and explicit variants. Preserve package names; publish variant channels, `<variant>-<sha12>-<run-id>-<attempt>` build tags and receipt-promoted `<variant>-vMAJOR.MINOR.PATCH` releases. Do not maintain old global aliases or delete historical tags.
- All Dockerfiles use the repository root as build context. CUDA Compose builds use `context: ../..`; Ascend Compose only runs published images, with builds handled by manifest/Bake.
- Internal bases use `base.target` and `base.context` and same-checkout Bake named contexts. The planner adds build ancestors without selecting them for publication. Child platforms must be supported by their parent.
- External bases need an explicit version tag and an explicit digest value or null. CUDA uses `nvcr.io/nvidia/pytorch:26.06-py3`. `luciole-ascend` uses `ascendai/torch-npu:2.10.0.post7-cann9.2.0-910b-ubuntu22.04-py3.12` with a null digest. `ascend-atc` pins `quay.io/ascend/cann:8.5.0-910b-ubuntu22.04-py3.11` by digest. Its entrypoint keeps the vendor CANN initialization sequence before delegating to shared SSH setup. Install AMCT ACL from the matching CANN release into the Toolkit and keep AMCT ONNX in its own Python environment so ATC continues to use the vendor Python packages.
- `BASE_IMAGE` is injected by the build tool. Direct Docker/Compose builds retain Dockerfile defaults and final-image `BASE_TAG` compatibility; these use the published base by default.
- `luciole-tensorrt-dev` uses `nvidia/cuda:12.9.2-cudnn-devel-ubuntu20.04` directly and builds on native amd64. Keep TensorRT on CUDA 12.x, use CPU ONNX Runtime, and keep CANN 8.5.0 x86 ATC and its 310B operators in an isolated compiler environment. ARM64 AscendCL stubs are linker inputs. The `Ascend310B4` OM smoke runs on the CPU and board inference requires separate verification.
- `luciole-cross-dev` builds two variants on native amd64. `cpu-ubuntu20.04` installs Python 3.11, the full developer shell, native CPU OpenCV and ONNX Runtime, and separate ARM64 C++ SDKs. Default to OpenCV 4.9.0 for native and cross-compiled C++. Use `/opt/opencv/4.9` for native CMake and pkg-config searches, register its `.409` libraries with the dynamic linker, and retain the apt-owned native configuration. Confine ARM64 OpenCV to the corresponding target searches. `cann8.5.0-310b-ubuntu20.04` inherits the CPU variant in the same-checkout build graph. Preserve key-only SSH, isolate CANN 8.5.0 ATC dependencies, and require both the CPU smoke and x86 ATC/ARM64 AscendCL checks.
- Keep the Bionic ARM64 SDK under `/opt/cross` with separate GCC 8.4 and 7.5 toolchains and one shared glibc 2.27 sysroot. Build OpenCV and GoogleTest with GCC 8.4. Assemble the sysroot from ARM64 packages without running ARM64 executables. Verify the link paths and ABI for both compilers in the CPU smoke and link the sysroot's AscendCL stub with GCC 8.4 in the CANN smoke. Board runtime verification remains separate.
- Keep the five ARM64 CMake profiles under `/opt/cross/targets` and preserve both legacy entries. Reuse Focal packages through links. Assemble Jammy and openEuler 22.03 LTS SP4 sysroots from pinned target packages and build their OpenCV and GoogleTest separately with Arm GNU 11 and 10. Only the CANN variant links the four sysroots to a single installation of the AscendCL headers and ARM64 stub. Test all five profiles against that installation.

## Shared scripts and Dockerfiles

- Choose ownership before adding dependencies: cross-repository reusable installers and resources belong to image-kit; Luciole-shared scripts and assets belong to `src/_scripts/<category>/` and `src/_assets/`; single-image requirements, scripts and configuration belong to `src/<image>/`.
- Separate installation mechanisms from dependency selection. Reuse existing installers with image-local requirements; a package being publicly available does not make it part of the shared default toolset. Share dependency lists only when consumers need the same set, retaining separate CUDA/Ascend installers where required.
- Adding packages does not require a new script. Prefer a requirements edit or a short direct Dockerfile command; use capability-named scripts without sequence numbers for substantial installation logic or conditional behavior. Promote scripts only for actual reuse and keep business dependencies out of common bases unless all inheriting images need them.
- Follow `.agents/skills/add-install-step/SKILL.md` for dependency additions. Preserve Ascend vendor constraints, place frequently changed image-specific layers after stable prerequisites where possible, and keep final mirror configuration and cleanup last among installation steps.
- `ascend-peft` alone may replace the parent pins for attrs, numpy, scipy, decorator and psutil with the versions required by the precompiled Triton Ascend 3.6.0 wheel. Keep the original base constraints unchanged, derive child constraints excluding only those five names, and retain `ascend-pip-check` plus smoke checks for every other recorded parent version.
- `luciole-ascend` owns the model deployment tools shared by the TorchNPU images. Install AMCT ACL into its Toolkit. Keep AMCT ONNX at `/opt/amct` and the ONNX tools and offline MindStudio Probe at `/opt/onnx`. Both environments resolve independently of the default Python constraints. Install the checksum-pinned AIS Bench and aclruntime wheels in the constrained vendor Python environment. Use the base smoke script to exercise the shared tools on all three images.
- `luciole-ascend` and `ascend-atc` use the shared ONNX requirements and CPU smoke checks. Build each `/opt/onnx` environment with its own vendor Python version and keep the CANN Python path out of the ONNX tool invocations.
- Copy each independently changeable shared file explicitly; `image-kit` automatically extracts non-`--from` `COPY` sources into manifest `inputs` (top-level `inputs` is optional for extra files). Keep capability `COPY + RUN` pairs adjacent; do not copy entire script/asset directories.
- Keep common Python development tools in `vendor/image-kit/assets/python-dev-requirements.txt`. CUDA and Ascend consume that file through separate pip installers because CUDA extras and Ascend vendor constraints differ.
- Preserve capability order in CUDA base: system, dev-tools, WSLg, pip, CMake, networking libraries, user and SSH. Python is supplied by NVIDIA. `luciole-ascend` is a separate ARM64 image built from the vendor TorchNPU base. Preserve vendor Python and CANN in both Ascend families.
- `opencv.sh` is currently disabled. Do not claim the NVIDIA OpenCV installation is quarantined or promise a particular apt OpenCV version without verifying a built image.
- CUDA base OpenCV smoke verifies an apt-owned CMake configuration and compiles/runs a probe with matching CMake, header and runtime versions; do not hardcode a historical Ubuntu package version. Keep Python cv2 import separate and retain advisory policy.
- ROS 2 is added in both final images. LLVM, devshell and cached pre-commit hooks are dev-only.
- Run devshell/precommit as the target user, then return to root for mirror configuration and cleanup. Select correct binaries for amd64/arm64.
- Run `finalize-mirror.sh` as root after all apt/pip installation. CUDA dev/runtime select Aliyun; Ascend selects upstream.
- CUDA base and Ascend images default to root. CUDA final Dockerfiles set `USER luciole`. The shared entrypoint in the CUDA and Ascend images starts sshd according to `SSH_MODE` and `SSH_USER` then execs the command. Managed non-root accounts start locked. All CUDA and Ascend images default to key-only SSH. CUDA final images prohibit root SSH by default (`SSH_USER=luciole`). `luciole-ascend` explicitly selects `SSH_USER=root`. Root password mode requires a mounted password file. In key-only mode, a missing or empty `authorized_keys` produces a startup message and SSH login requires a configured public key. The installer seeds the image's file at build time and the entrypoint leaves the SSH directory and key file untouched.
- Do not change software versions, SSH policy or existing smoke assertions merely to make a build refactor pass.

## CI and verification

- Use Ruff with an 88-character line length and double quotes. Preserve the Python 3.11 target and the existing lint rules; use ty with its default configuration.
- Use `uv run --no-sync pre-commit install` to enable repository hooks and `uv run --no-sync pre-commit run --all-files` to check all tracked files. Ruff and ty hooks use the locked dev environment. Consumer hooks skip `vendor/`; run the component hooks separately.

- Keep `uv.lock` synchronized with project and local component dependencies. CI uses `uv sync --locked`; never use a moving component branch or bypass stale lockfiles.

- Run `uv sync --locked --extra dev`, activate `.venv`, then run `python -m tools.check_repository`, `python -m tools.images validate`, `python -m ruff check tools`, `python -m ruff format --check tools`, `python -m pytest`, and `python -m pytest --basetemp=.pytest-temp/image-kit vendor/image-kit/tests` after changing build tooling or contracts. Run pytest from the repository root to keep each suite's temporary files under `.pytest-temp/`.
- Build/test affected images on native amd64 and arm64. No QEMU. Use `plan --target <name>/<variant>` or `plan --all`, then `bake --platform <platform> --mode load`, `docker buildx bake`, and `test` as documented in the root README.
- Component pin (`vendor/image-kit`) and `.gitmodules` changes rebuild all images; every checkout that validates manifests or builds images initializes submodules recursively.
- Plan changes through actual copied inputs and smoke dependencies, then propagate to downstream consumers. README and Compose changes do not trigger image builds; tooling/schema/workflow changes do.
- PR jobs have contents:read only, never log in to GHCR, and never push images or caches. Publishing jobs have contents:read and packages:write.
- The reusable native workflow builds, loads and tests a same-commit graph before pushing selected images by digest. All native workers must succeed before merging public manifests.
- After digest export, run `test --metadata` to pull the immutable published images and repeat the native smoke tests before `collect`. Publication can re-solve layers; cache reuse does not prove that the export matches the first tested image. Retain the collection config-digest comparison.
- Native workers must free unused hosted-runner SDKs and preloaded Docker images before creating Buildx, retain host Python/Node/Docker, limit BuildKit solver parallelism to one, and report disk usage even on failure. Account for both BuildKit cache and locally loaded smoke-test images when changing the graph.
- Every smoke script lives in `src/_tests`, uses `_lib.sh`, and explicitly declares `variants[].tests[].library`, `variants[].tests[].script` and its inputs in the manifest. CUDA base is advisory; CUDA dev/runtime and Ascend are required. Ascend hardware checks are separate and must run on a compatible NPU host. Missing scripts/build/container failures are always fatal. Pass SMOKE_HARD_GATE explicitly.
- Preserve the separate manual linker-diagnostic workflow and historical evidence; existing upstream issues are outside this migration.
- Generated plans, Bake configurations and digest metadata are CI artifacts, not checked-in sources.
- Transfer full Bake metadata through files/stdin, never environment variables or command-line arguments; whole-graph provenance can exceed Linux exec limits. Encode embedded action output with `toJSON` inside a quoted heredoc.

## Documentation sync

- After modifying a Dockerfile, manifest or Compose file, update its image README.md and README_zh.md together. Both must cross-link.
- Shared-script feature changes require updates to all affected image guides.
- Keep root and image `README.md` / `README_zh.md` pairs synchronized and cross-linked. Write all documents under `docs/` in English only; do not require or add translated docs. Keep commands, tag behavior, test policy, tools and defaults accurate in both README languages.
- Update AGENTS.md when build or maintenance conventions change. Historical diagnostic documents must clearly distinguish past evidence from current guarantees.

## Commit message format

- Format commit subjects as `<Type>: <summary>`, where `Type` is one of `Feat`, `BugFix`, `Refactor`, or `Doc`.
- Separate the subject from the body with a blank line.
- Describe changes in the body as a numbered list.

```text
Refactor: Synchronize shared installers and SSH behavior

1. Align shared scripts and pass installation options explicitly.
2. Update related configuration, bilingual documentation and tests.
```

## Unified v2 publication

Use one worker per dependency component and native platform, pass `--component` to worker
commands and qualify artifacts with `worker_id` and run attempt. Keep the full plan for merge.
`luciole-ascend` defaults to root with HOME=/root to read the vendor CANN environment; omit UID/GID/groups
from its manifest. Its Bash smoke override restores the installed environment and explicitly
checks the real entrypoint and public-key root SSH login.
The openEuler image uses the shared user installer with DNF-provided sudo, then adds
`luciole` to `HwHiAiUser` with the device GID. Run the developer shell, SSH and NPU
tests as `luciole`. Mount the SSH directory read-only at `/home/luciole/.ssh` with
ownership 1000:1000, modes 0700/0600 and `create_host_path: false`.
Other Ascend Compose files mount `${SSH_CONFIG_DIR:-./secret}` read-only at `/root/.ssh`
with `create_host_path: false`. Prepare mounted SSH directories and key files with root
ownership and modes 0700/0600 for login. `luciole-cuda-dev` keeps WSLg/X11 mounts in the
optional `docker-compose.wslg.yml` overlay.

The CUDA dev, TensorRT dev and cross-dev Compose services start in `/work` and
bind the image-local `mount/` and `.ssh/` directories. These services and the
Ascend Compose services bind `./configs/zsh_history` and `./configs/bash_history`
to the corresponding dotfiles in the login user's home (`/home/luciole` for Euler).
Exclude the development workspace, SSH directories and shell history files from Git and Docker build contexts.

Use the shared v2 plan and derived native worker matrix. Validate/build/test before digest publication; merge checks all required workers and the full identity before updating tags. Formal versions promote a verified main receipt without rebuilding or creating Git tags. Keep component publication before consumer pin commits. Docs are English-only; README pairs remain bilingual.
