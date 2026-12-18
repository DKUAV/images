# DKUAV Images

DKUAV / Luciole 系列容器镜像仓库。已发布的镜像使用 `ghcr.io/dkuav/<image>`。

> English documentation: [README.md](README.md)

## 镜像一览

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

### CUDA 系列（`linux/amd64`、`linux/arm64`）

| 镜像 | 适用场景 | 主要内容 | 烟测策略 |
| --- | --- | --- | --- |
| [luciole-cuda-base](src/luciole-cuda-base/README_zh.md) | 派生自定义 CUDA 镜像 | PyTorch 26.06 / CUDA、CMake、micromamba、Python 开发与视觉包、网络库、WSLg、SSH | 仅报告断言失败 |
| [luciole-cuda-dev](src/luciole-cuda-dev/README_zh.md) | 日常交互式开发 | Base + ROS 2 Jazzy、LLVM 21、zsh/Neovim 开发环境、预缓存 pre-commit hooks | 必须通过 |
| [luciole-cuda-runtime](src/luciole-cuda-runtime/README_zh.md) | 部署运行 / CI 环境 | Base + ROS 2 Jazzy（继承基础构建工具，不含开发 shell 与 LLVM） | 必须通过 |

> **说明：** `luciole-cuda-runtime` 继承了 base 的工具链，并非精简版 CUDA runtime 镜像。`luciole-cuda-dev` 与 `luciole-cuda-runtime` 在安装完成后会将持久化的 `apt` 和 `pip` 源切换为阿里云；`luciole-cuda-base` 保持上游源。

### TensorRT 开发环境（`linux/amd64`）

[luciole-tensorrt-dev](src/luciole-tensorrt-dev/README_zh.md) 包含 TensorRT 10.13.0、CPU 版 ONNX Runtime、ARM64 工具链，以及面向昇腾 310B 的 CANN 8.5.0 x86 ATC。烟测必须通过。

### 交叉编译开发环境（`linux/amd64`）

[luciole-cross-dev](src/luciole-cross-dev/README_zh.md) 从同一构建图发布两个 tag。`cpu-ubuntu20.04` 包含开发环境、CPU 版 ONNX Runtime、x86 OpenCV 和 Focal ARM64 SDK。两版均提供 Ubuntu 22.04 和 openEuler 22.03 LTS SP4 ARM64 SDK，以及 Bionic ARM64 SDK，包含 GCC 8.4 和 7.5，以及共用的 glibc 2.27 sysroot、OpenCV 和 GoogleTest。`cann8.5.0-310b-ubuntu20.04` 继承 CPU 版，增加 CANN 8.5.0 x86 ATC、310B 算子和 ARM64 AscendCL 链接文件。两版烟测均必须通过。

### 昇腾 Ascend 系列（`linux/arm64`）

| 镜像 | 适用场景 | 主要内容 | 烟测策略 |
| --- | --- | --- | --- |
| [luciole-ascend](src/luciole-ascend/README_zh.md) | 昇腾 910B 开发与部署 | TorchNPU 2.10.0.post7、CANN 9.2.0、开发 shell、micromamba、AMCT、ONNX 工具、MindStudio Probe、AIS Bench | 必须通过 |
| [ascend-peft](src/ascend-peft/README_zh.md) | 模型微调与结构可视化 | `luciole-ascend` + PEFT、Transformers、Triton Ascend、Flash Linear Attention、Graphviz/torchview、pycocotools、TensorBoard | 必须通过 |
| [ascend-torch-infer-server](src/ascend-torch-infer-server/README_zh.md) | 推理服务部署 | `ascend-peft` + Flask、Flask-CORS、MinIO Python SDK | 必须通过 |
| [ascend-atc](src/ascend-atc/README_zh.md) | 模型转换与 INT8 量化 | CANN 8.5.0 ATC（`Ascend910B2` / `Ascend310B4`）、AMCT ONNX 与 ACL、ONNX 工具、MindStudio Probe、AIS Bench、开发工具 | 必须通过 |
| [luciole-euler](src/luciole-euler/README_zh.md) | ARM64 原生开发与 OM 推理 | openEuler 22.03、CANN 8.5.0（910B3）、AscendCL、Python ACL、AMCT、ONNX、OpenCV 4.9.0 + contrib、Qt 5 | 必须通过 |

> **说明：** 所有昇腾镜像均保持上游软件源。`luciole-ascend` 跟随上游版本标签（不固定 digest）；`ascend-atc` 通过 digest 固定 CANN 8.5.0 基础镜像。NPU 硬件验证（`src/_tests/npu-ascend.sh`）需在兼容的 NPU 宿主机上单独运行。

## 快速开始

拉取并启动交互式 CUDA 开发容器：

```bash
docker pull ghcr.io/dkuav/luciole-cuda-dev:pytorch26.06-py3
docker run --rm -it --gpus all ghcr.io/dkuav/luciole-cuda-dev:pytorch26.06-py3
```

### 默认用户与 SSH 行为

所有镜像均通过共享入口脚本按 `SSH_MODE` 启动 `sshd`，随后以 Dockerfile 指定的 `USER` 执行容器命令。

| 镜像系列 | 默认用户 | HOME / 工作目录 | 默认 `SSH_MODE` | 说明 |
| --- | --- | --- | --- | --- |
| `luciole-cuda-base` | `root` | 沿用上游 | `key-only`（`SSH_USER=luciole`） | 未配置 `authorized_keys` 时仍正常启动；登录前将公钥加入 `/home/luciole/.ssh/authorized_keys`，或传 `SSH_MODE=password` + `SSH_PASSWORD_FILE`。 |
| `luciole-cuda-dev` / `runtime` | `luciole`（1000:1000） | `/home/luciole` | `key-only`（`SSH_USER=luciole`） | 默认禁止 root SSH 登录。 |
| `luciole-euler` | `luciole` (1000:1000) | `/home/luciole`, `/work` | `key-only` (`SSH_USER=luciole`) | 免密 sudo，附加组 `HwHiAiUser`。 |
| 其他昇腾镜像 | `root` | `/root`、`/work` | `key-only`（`SSH_USER=root`） | 未配置 `authorized_keys` 时仍正常启动；登录前添加公钥即可。root 密码登录需传 `SSH_MODE=password` + `SSH_PASSWORD_FILE`。 |

无需 SSH 时传入 `-e SSH_MODE=disabled`。各镜像文档中均提供了可直接使用的 `docker run` 与 `docker compose` 示例。

## 本地构建与烟测

### 环境准备

- Git、支持 Buildx 的 Docker 引擎、Python 3.11+ 与 [uv](https://docs.astral.sh/uv/)
- 与目标架构一致的原生宿主机（`linux/amd64` 或 `linux/arm64`，不使用 QEMU 跨架构构建）

### 1. 初始化子模块与开发环境

本仓库使用固定提交的 `vendor/image-kit` 子模块（v2 schema）驱动构建计划、Bake 生成与烟测；`tools/` 负责 Luciole 仓库专属的策略校验。

```bash
git submodule update --init --recursive
uv sync --locked --extra dev
source .venv/bin/activate
```

*（PowerShell 下使用 `.venv\Scripts\Activate.ps1` 激活环境，并使用 `$revision = git rev-parse HEAD` 获取提交号。）*

可选——启用仓库的 pre-commit 钩子（基础文件检查、Ruff、ty 类型检查）：

```bash
uv run --no-sync pre-commit install
uv run --no-sync pre-commit run --all-files
```

*（本仓库钩子会跳过 `vendor/`；`vendor/image-kit` 的钩子需在子模块目录中单独运行。）*

### 2. 校验、构建与烟测

在仓库根目录执行以下命令（`image-kit build` 会自动推断宿主机平台、Git 提交号与仓库配置）：

```bash
# 静态校验（同时覆盖 schema v2 与 Luciole 仓库策略）
python -m tools.check_repository
image-kit list

# 一键规划、构建（含本地父镜像依赖）并运行原生烟测
image-kit build luciole-cuda-dev
# 常用选项：--dry-run（仅预览目标不调用 Docker）、--no-test、--all、--platform linux/arm64
```

如需查看中间生成的 `build-plan.json` / `docker-bake.load.json` 或按 Git 变更筛选（`plan --base <sha> --head <sha>`），也可直接调用底层分步命令：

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

- 选择子镜像时会自动构建并测试当前工作区的父镜像，且不会将父镜像纳入发布集合。
- 生成的 `build-plan.json` 与 `docker-bake.*.json` 均已被 Git 忽略。

### 直接 Docker / Compose 构建（仅限 CUDA）

仍可直接通过 Docker 或 Compose 构建 CUDA 镜像，默认基于**已发布**的父镜像：

```bash
cd src/luciole-cuda-dev
docker compose build
# 或在仓库根目录执行：
docker build -f src/luciole-cuda-dev/Dockerfile -t luciole-cuda-dev .
```

若需联调当前工作区未发布的父镜像改动，请使用上方的清单/Bake 流程。昇腾系列的 Compose 文件仅用于运行已发布镜像，详见[使用 NPU](src/luciole-ascend/README_zh.md#使用-npu)。

## CI、标签与发布机制

每个镜像目录均通过 `image.yml` 声明基础镜像、目标平台、构建参数、复制输入与烟测契约。

```mermaid
graph LR
  P["校验 + 计划"] --> A["amd64 CUDA：构建 + 烟测"]
  P --> B["arm64 CUDA：构建 + 烟测"]
  P --> C["arm64 昇腾：构建 + 烟测"]
  A --> X["按 Digest 推送"]
  B --> Y["按 Digest 推送"]
  C --> Y
  X --> M["核对完整平台集合 + 合并标签"]
  Y --> M
```

### 标签规范

| 用途 | 格式 | 策略 |
| --- | --- | --- |
| Variant 通道 | `<variant>` | 仅在 `main` 分支验证发布成功后推进。 |
| 不可变构建标签 | `<variant>-<sha12>-<run-id>-<attempt>` | 禁止以不同内容覆盖。 |
| 正式版本 | `<variant>-vMAJOR.MINOR.PATCH` | 基于已验证的 `main` 发布收据直接提升，不重新构建。 |

旧的全局别名（`latest`、`main`、裸 SHA）已停止更新，历史制品仍保留。由于跟随标签的上游基础镜像内容可能变化，需要严格复现时请锁定镜像 digest。

### 流水线规则

- **Pull Request：** 仅在原生 amd64/arm64 runner 上构建并烟测受影响镜像及其依赖，不登录仓库、不推送镜像、不写缓存。纯文档 PR 仅执行静态校验。
- **变更感知：** 修改共享脚本、资产或烟测输入会自动触发所有受影响的消费者及下游镜像。仅修改 README/Compose 不触发构建；修改工具链、schema、工作流、`.gitmodules` 或 `vendor/image-kit` 提交指针会触发全量重建。
- **烟测门禁：** `luciole-cuda-base` 断言失败仅作报告；其余镜像均须全部通过才允许发布。构建失败、Docker 异常或缺失脚本一律阻断。
- **合并前复验：** 按 digest 推送后，CI 会拉取不可变的已推送镜像再次执行原生烟测（`test --metadata`），通过后才合并多架构公开标签。

## 新增或修改镜像

1. 在 `src/<image>/` 下创建小写连字符命名的目录，包含 `Dockerfile`、`image.yml`、可选的 `docker-compose.yml`，以及互链的中英文 `README.md` / `README_zh.md`。
2. 在 `image.yml` 中声明基础镜像、平台、构建参数与烟测契约（`Dockerfile` 中非 `--from` 的 `COPY` 文件与 `tests[].library` 会自动纳入变更检测，无需修改 CI 工作流矩阵）。
3. 独立共享脚本保持相邻的 `COPY + RUN` 写法；烟测脚本放在 `src/_tests/`，在 `library` 中声明 `_lib.sh`（若额外 `source` 其他辅助脚本，再填到 `tests[].inputs`）。
4. 在仓库根目录运行完整本地检查：

```bash
python -m image_kit validate
python -m tools.check_repository
python -m pytest
python -m pytest --basetemp=.pytest-temp/image-kit vendor/image-kit/tests
```

随后在受影响平台的原生宿主机上运行构建与烟测。若改动涉及 `vendor/image-kit`，请先提交并发布组件仓库，再更新本仓库的子模块指针。

## 进阶文档

`docs/` 下的文档统一使用英文维护，根目录及各镜像 README 保持中英双语同步。

- [构建架构（Build Architecture）](docs/build-architecture.md) — 原生 worker 调度、缓存策略、烟测复验与 digest 发布流程。
- [清单参考（Manifest Reference）](docs/manifest-reference.md) — Schema v2 约定、Luciole 仓库规则与常用 CLI 用法。
- [Image-Kit v2 迁移说明（Migration Notes）](docs/image-kit-migration.md) — 迁移至统一 `image-kit` 0.2 引擎的变更摘要。
- [OpenCV 状态分析（历史记录）](docs/opencv-status.md) 与 [链接器诊断（历史记录）](docs/ld-cache-notes.md) — 早期 NVIDIA 基础镜像的排查记录（当前 `opencv.sh` 未启用，CUDA base 烟测仅校验 apt 所属的 CMake OpenCV 编译与运行版本一致）。
- [发布工作流](.github/workflows/publish-images.yml) — GitHub Actions CI/CD 定义。
