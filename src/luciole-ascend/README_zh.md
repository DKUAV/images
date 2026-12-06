# luciole-ascend

面向鲲鹏 ARM64 与昇腾 910B 的开发及模型部署基础镜像，基于 `ascendai/torch-npu:2.10.0.post7-cann9.2.0-910b-ubuntu22.04-py3.12`。

> English documentation: [README.md](README.md)

## 镜像概览

| 属性 | 说明 |
| --- | --- |
| 镜像地址 | `ghcr.io/dkuav/luciole-ascend:2.10.0.post7-cann9.2.0-910b-ubuntu22.04-py3.12` |
| 支持平台 | `linux/arm64` |
| 基础镜像 | `ascendai/torch-npu:2.10.0.post7-cann9.2.0-910b-ubuntu22.04-py3.12`（固定版本标签，不固定 digest） |
| 默认用户 / 工作目录 / Shell | `root`（`HOME=/root`）/ `/work` / Bash（登录 shell 为 `zsh`） |
| 默认 SSH 模式 | `key-only`（`SSH_USER=root`；未配置 `authorized_keys` 时仍正常启动） |
| 软件源 | 保持上游 `apt` 与 `pip` 源 |
| 烟测策略 | 必须通过（仅需 CPU；NPU 硬件检查需在宿主机单独运行 `src/_tests/npu-ascend.sh`） |

## 快速开始

### 使用 NPU

需准备 ARM64 宿主机、配套版本的昇腾 910B 驱动及 Ascend Docker Runtime（版本配套见[昇腾官方兼容性表](https://www.hiascend.com/developer/download/compatibility)）：

```bash
IMAGE=ghcr.io/dkuav/luciole-ascend:2.10.0.post7-cann9.2.0-910b-ubuntu22.04-py3.12
docker pull "$IMAGE"

# 无 SSH 的交互式会话
docker run --rm -it --runtime=ascend -e ASCEND_VISIBLE_DEVICES=0 -e SSH_MODE=disabled "$IMAGE"

# NPU 硬件验证
docker run --rm -i --runtime=ascend -e ASCEND_VISIBLE_DEVICES=0 -e SSH_MODE=disabled "$IMAGE" \
  bash -s < src/_tests/npu-ascend.sh
```

### 使用 Docker Compose（开启 SSH）

目录内的 [docker-compose.yml](docker-compose.yml) 用于直接运行已发布镜像：启用 `runtime: ascend`、分配 `8 GiB` 共享内存、开启 `SYS_PTRACE` / `seccomp:unconfined` 调试能力，挂载 `./mount` 到 `/work`，将 `${SSH_CONFIG_DIR:-./secret}`（须在宿主机预先创建）只读挂载到 `/root/.ssh`，映射 SSH 端口 `8101:22`，且 `ASCEND_VISIBLE_DEVICES` 默认为 `0,1,2,3,4,5,6,7`。

在 Linux 宿主机的仓库根目录执行：

```bash
docker info --format '{{json .Runtimes}}'  # 确认 ascend runtime 已注册
sudo install -d -m 0700 src/luciole-ascend/secret
sudo install -m 0600 ~/.ssh/id_ed25519.pub src/luciole-ascend/secret/authorized_keys
# 可选：宿主机不足 8 张 NPU 或只需部分卡时覆盖设备列表
# export ASCEND_VISIBLE_DEVICES=0,1
mkdir -p src/luciole-ascend/configs
(umask 077 && touch src/luciole-ascend/configs/{zsh_history,bash_history})
docker compose -f src/luciole-ascend/docker-compose.yml pull
docker compose -f src/luciole-ascend/docker-compose.yml up -d
docker compose -f src/luciole-ascend/docker-compose.yml exec app npu-smi info
docker compose -f src/luciole-ascend/docker-compose.yml exec app zsh
```

使用 Docker Compose 2.23.1 或更新版本。首次启动前准备好历史文件，避免 Compose 将缺失的源路径创建为目录。容器内的 `/root/.zsh_history` 和 `/root/.bash_history` 会分别写到本镜像目录的 `configs/zsh_history` 和 `configs/bash_history`。需要代理时，在 `docker-compose.yml` 中填写默认留空的大小写代理变量。

> **SSH 与权限提示：** `src/luciole-ascend/secret/` 与 `authorized_keys` 必须归属 `root`，权限分别为 `0700` 和 `0600`。服务端主机密钥位于 `/etc/ssh/ssh_host_*`（不在该挂载目录内）。若需开启 root 密码登录，须设置 `SSH_MODE=password` 并挂载非空 `SSH_PASSWORD_FILE`。仅在可信网络暴露 22 端口。

## 内置内容

| 类别 | 说明 |
| --- | --- |
| 厂商软件栈 | Python 3.12、PyTorch 2.10.0、TorchNPU 2.10.0.post7、CANN 9.2.0（登录 shell 和入口脚本自动加载；`HOME=/root` 确保可读 root 所属的 CANN 脚本） |
| 系统与开发工具 | 共享开发工具（含 Graphviz `dot`）、`landscape-common`、CMake `4.3.2`、`micromamba` `2.10.0`、SSH、zsh/Neovim 开发 shell（按 ARM64 校验 Sheldon、zoxide、Witr 二进制）。不含 ROS 2 与 CUDA 网络库。 |
| 三套 Python 环境 | 厂商 Python 3.12、`/opt/amct` 与 `/opt/onnx` 均内置[开发与打包工具](../_assets/ascend-python-dev-requirements.txt)（`uv`、`ty`、`ruff`、`pytest`、`setuptools`、`hatchling`、`uv_build` 等）与[视觉依赖](../_assets/ascend-vision-requirements.txt)（`opencv-contrib-python`、`scikit-image`、`h5py`），各自独立解析约束。 |
| 厂商依赖保护 | 严格保护厂商预装包版本。依赖检查仅放行三条精确匹配的已知上游诊断（`mindstudio-kl 26.2.0` 的 NumPy 约束及 `ms-service-profiler 26.0.0` 缺失的两个 OTLP exporter），其余冲突均阻断构建。 |

> **Micromamba：** 运行 `micromamba --version` 验证校验过的 ARM64 二进制，环境创建示例见 [luciole-cuda-base](../luciole-cuda-base/README_zh.md#micromamba)。如需 PEFT 及 `graphviz`/`torchview` Python 包，请使用派生镜像 [ascend-peft](../ascend-peft/README_zh.md)。

## 模型编译与部署

### AMCT 量化

- **AMCT ACL 9.2.0：** 安装于 CANN Toolkit，支持通过 `--compression_optimize_conf` 的 `calibration` 段执行 ATC 内联校准（需 NPU 宿主机），详见 [ATC 压缩配置文档](https://www.hiascend.com/document/detail/zh/CANNCommunityEdition/920beta1/devaids/atctool/docs/zh/user_guides/atc_tools/CLI_options/--compression_optimize_conf.md)。
- **AMCT ONNX 0.24.1：** 安装在 `/opt/amct` 独立 Python 3.12 环境中，配套 ONNX 1.18.0、ONNX Runtime 1.20.0 与自定义算子（[amct-requirements.txt](amct-requirements.txt)），详见 [AMCT ONNX 版本配套表](https://www.hiascend.com/doc_center/source/en/CANNCommunityEdition/910/devaids/amct/atlasamct_16_0014.html)。

在 CPU 上执行校准并编译 INT8 OM 模型（ONNX Runtime 1.20 要求 ONNX IR 版本 ≤ 10，见 [ORT 兼容性表](https://onnxruntime.ai/docs/reference/compatibility.html)）：

```bash
mkdir -p output
INPUT_SHAPE='images:1,3,640,640'
amct_onnx calibration --model=model.onnx --save_path=output/model-int8 \
  --input_shape="$INPUT_SHAPE" --data_dir=calibration/images \
  --data_types=float32 --batch_num=1 &&
atc --framework=5 --model=output/model-int8_deploy_model.onnx \
  --output=output/model-int8 --soc_version=Ascend910B2 --input_shape="$INPUT_SHAPE"
```

*（请将按模型实际预处理导出的 NCHW float32 校准样本放入 `calibration/images/`，并按需调整 `INPUT_SHAPE` 与 `--batch_num`。完整参数见 `amct_onnx calibration --help`。）*

### ONNX 工具与 MindStudio Probe（`/opt/onnx`）

`/opt/onnx` 下通过 `uv` 创建了独立的 Python 3.12 环境（[onnx-requirements.txt](../_assets/onnx-requirements.txt)），包含 `onnx`、`onnxruntime`（CPU）、`onnxsim`、`onnxslim`、`onnxoptimizer`、`onnx-graphsurgeon`、`onnxconverter-common`、`onnxscript` 与 `mindstudio-probe>=26.2.0`：

```bash
/opt/onnx/bin/python -c "import onnx; print(onnx.__version__)"
/opt/onnx/bin/msprobe --help
# 或在 Bash 中激活：
source /opt/onnx/bin/activate
```

> **说明：** `/opt/onnx` 中的 MindStudio Probe 用于**离线分析**；进程内精度调试要求 `msprobe`、PyTorch 与 TorchNPU 位于同一 Python 环境。

### OM 推理与基准测试（AIS Bench）

厂商 Python 3.12 环境内置 SHA-256 校验的 `ais-bench` 与 `aclruntime` 0.0.2（[ais-bench-requirements.txt](ais-bench-requirements.txt)，详见 [AIS Bench 指南](https://gitee.com/ascend/tools/blob/master/ais-bench_workload/tool/ais_bench/README.md)）。在[启用 NPU 的容器](#使用-npu)中运行：

```bash
python3 -m ais_bench --model /work/model.om --device 0
```

## 本地构建与测试

在原生 ARM64 宿主机上按[根文档](../../README_zh.md#本地构建与烟测)准备好工具后，在仓库根目录执行：

```bash
python -m image_kit plan --target luciole-ascend/2.10.0.post7-cann9.2.0-910b-ubuntu22.04-py3.12 --output build-plan.json
revision=$(git rev-parse HEAD)
python -m image_kit bake --plan build-plan.json --owner dkuav \
  --revision "$revision" --platform linux/arm64 --mode load --output docker-bake.load.json
docker buildx bake -f docker-bake.load.json
python -m image_kit test --plan build-plan.json --owner dkuav \
  --revision "$revision" --platform linux/arm64
```

- `docker-compose.yml` 仅用于运行已发布镜像（不含 `build` 段）；直接 `docker build` 需在仓库根目录执行并基于上游标签构建。
- 必过烟测覆盖三套 Python 环境、AMCT ACL 与 ONNX CPU 校准 + `Ascend910B2` INT8 OM 编译、ONNX 工具与 `msprobe`、`ais_bench`，以及真实入口脚本的 root SSH 登录（校验拒绝未授权密钥，并在授权登录后验证 CANN）。
- CI 与标签规范详见[构建架构](../../docs/build-architecture.md)与[清单参考](../../docs/manifest-reference.md)。
