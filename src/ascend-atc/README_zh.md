# ascend-atc

面向 ARM64 的昇腾模型转换与 INT8 量化镜像，基于华为 CANN `8.5.0-910b-ubuntu22.04-py3.11`，支持通过 ATC、AMCT ONNX/ACL、ONNX 工具、MindStudio Probe 与 AIS Bench 面向 `Ascend910B2` 和 `Ascend310B4` 编译与验证模型。

> English documentation: [README.md](README.md)

## 镜像概览

| 属性 | 说明 |
| --- | --- |
| 镜像地址 | `ghcr.io/dkuav/ascend-atc:8.5.0-910b-ubuntu22.04-py3.11` |
| 支持平台 | `linux/arm64` |
| 基础镜像 | `quay.io/ascend/cann:8.5.0-910b-ubuntu22.04-py3.11`（在 `image.yml` 中固定 digest） |
| 默认用户 / 工作目录 / Shell | `root`（`HOME=/root`）/ `/work` / Bash（自动加载 CANN；支持 `zsh -l`） |
| 默认 SSH 模式 | `key-only`（`SSH_USER=root`；未配置 `authorized_keys` 时仍正常启动） |
| 烟测策略 | 必须通过（仅需 CPU；验证 `Ascend910B2` 与 `Ascend310B4` 的浮点与 INT8 OM 编译） |

镜像包含 Bubblewrap、libseccomp 和位于 `/opt/atc-submission-rootfs` 的独立 Ubuntu 24.04 C++/OpenCV 回调工具链。ATC Tools 在组装部署镜像时加入指定版本的 AIP SDK 和应用 wheel。

Ubuntu 22.04 主容器（`/usr/local`）和回调沙箱（`/usr`）分别原生编译 OpenCV 4.9.0 的 `core`、`imgproc` 和 `imgcodecs` 动态库。请在各自的目标环境中使用 `find_package(OpenCV 4.9.0 EXACT CONFIG REQUIRED COMPONENTS core imgproc imgcodecs)` 重新构建 SDK。三个 Python 环境均使用 `opencv-contrib-python==4.9.0.80` 和 NumPy 1.x。

## 快速开始

拉取（或本地构建）镜像，并挂载包含 `model.onnx` 与校准数据的可写工作目录：

```bash
IMAGE=ghcr.io/dkuav/ascend-atc:8.5.0-910b-ubuntu22.04-py3.11
docker pull "$IMAGE"
mkdir -p work

# 离线交互式 Bash 会话（如需 zsh 可在末尾追加 `zsh -l`）
docker run --pull=never --rm -it --network=none -e SSH_MODE=disabled \
  --mount "type=bind,source=$PWD/work,target=/work" "$IMAGE"
```

> **离线环境迁移：** 使用 `docker save -o ascend-atc.tar "$IMAGE"` 导出，在离线 ARM64 宿主机通过 `docker load -i ascend-atc.tar` 导入后即可使用相同命令运行。

### 使用 Docker Compose

如需常驻的 CPU 模型转换环境并开启回环地址 SSH（`127.0.0.1:8101:22`），可使用本地 [docker-compose.yml](docker-compose.yml)（挂载 `./work` 到 `/work`，并将 `${SSH_CONFIG_DIR:-./secret}` 只读挂载到 `/root/.ssh`）：

```bash
mkdir -p src/ascend-atc/work
sudo install -d -o root -g root -m 0700 src/ascend-atc/secret
# 可选：添加公钥以启用 SSH 登录
# sudo install -o root -g root -m 0600 "$HOME/.ssh/id_ed25519.pub" src/ascend-atc/secret/authorized_keys
mkdir -p src/ascend-atc/configs
(umask 077 && touch src/ascend-atc/configs/{zsh_history,bash_history})
docker compose -f src/ascend-atc/docker-compose.yml up -d
```

使用 Docker Compose 2.23.1 或更新版本。首次启动前准备好历史文件，避免 Compose 将缺失的源路径创建为目录。容器内的 `/root/.zsh_history` 和 `/root/.bash_history` 会分别写到本镜像目录的 `configs/zsh_history` 和 `configs/bash_history`。需要代理时，在 `docker-compose.yml` 中填写默认留空的大小写代理变量。

## 内置内容

镜像通过三套隔离的 Python 3.11 环境避免厂商 ATC、AMCT ONNX 与现代 ONNX/服务依赖之间的冲突：

| 环境 | 路径 | 主要内容 |
| --- | --- | --- |
| 厂商 Python 3.11 | 系统 `python3.11` | ATC 编译依赖（[CANN 文档](https://www.hiascend.com/doc_center/source/en/CANNCommunityEdition/850/softwareinst/instg/instg_0054.html)）、SHA-256 固定的 `ais-bench` 与 `aclruntime 0.0.2`、`PATH` 中的 `uv`/`uvx`/`ty`、数据交互工具（`ipython`、`pandas`、`polars`、`matplotlib`、`seaborn`、Excel 读取）、[开发打包](../_assets/ascend-python-dev-requirements.txt)与[视觉](../_assets/ascend-vision-requirements.txt)工具（[atc-requirements.txt](atc-requirements.txt)） |
| AMCT ONNX | `/opt/amct` | AMCT ONNX `0.23.2`、ONNX `1.14.0`、ONNX Runtime `1.16.0` 及自定义算子（[AMCT 8.5.0 配套表](https://www.hiascend.com/doc_center/source/en/CANNCommunityEdition/850/devaids/amct/atlasamct_16_0017.html)）、开发与视觉工具（`amct_onnx` 自动忽略 Toolkit `PYTHONPATH`） |
| ONNX 与服务工具 | `/opt/onnx` | [ONNX 工具集](../_assets/onnx-requirements.txt)（`onnx`、`onnxruntime` CPU、`onnxsim`、`onnxslim`、`onnxoptimizer`、`onnx-graphsurgeon`、`onnxconverter-common`、`onnxscript`、`mindstudio-probe`）、FastAPI、Uvicorn、SQLite（支持 WAL）、开发与视觉工具 |

- **Ascend310B4 支持：** 将来自 CANN `8.5.T63` 发布目录且经 SHA-256 校验的 310B 算子包安装进 CANN `8.5.0` Toolkit。
- **AMCT ACL 8.5.0：** 安装于 CANN Toolkit，支持通过 `--compression_optimize_conf` 执行 ATC 内联校准（需挂载兼容 NPU，见 [ATC 压缩配置文档](https://www.hiascend.com/doc_center/source/en/canncommercial/850/devaids/atctool/atlasatcparam_16_0059.html)）。
- **开发工具：** 与 `luciole-ascend` 共用工具与交互 shell（`zsh` + Oh My Zsh、Neovim + NvChad、`tmux`、`ripgrep`、`clangd`、`fzf`、`eza`、`starship`、`sheldon`、`zoxide`、`witr`、`micromamba`）。

## 常用工作流

### 1. 编译浮点基线模型（`Ascend910B2` / `Ascend310B4`）

在容器内按目标设备设置 `SOC`（见 [ATC 8.5.0 SoC 参数](https://www.hiascend.com/doc_center/source/en/CANNCommunityEdition/850/devaids/atctool/atlasatcparam_16_0036.html)）和模型固定输入形状 `INPUT_SHAPE`：

```bash
SOC=Ascend910B2        # 或 Ascend310B4
INPUT_SHAPE='images:1,3,640,640'
mkdir -p output
atc --framework=5 --model=model.onnx --output=output/model-fp \
  --soc_version="$SOC" --input_shape="$INPUT_SHAPE"
```

### 2. CPU INT8 校准（AMCT ONNX）与 OM 编译

1. 按模型真实预处理导出连续小端原始 `.bin` 批次至 `calibration/images/`（从 `.npy` 转换：`np.ascontiguousarray(np.load(path), dtype="<f4").tofile(output_path)`）。多输入模型为每个输入单独建目录并使用一致的补零文件名，在 AMCT 选项中用分号按相同顺序分隔。
2. 复制[校准配置模板](calibration.cfg)，修改 `batch_num`（AMCT 按字典序读取文件）及可选的 `skip_layers`（见 [AMCT 校准参数文档](https://www.hiascend.com/document/detail/en/canncommercial/850/devaids/amct/atlasamct_16_0337.html)）：

```bash
cp /opt/ascend-atc/calibration.cfg quant.cfg
# 运行 AMCT 前请按实际校准集修改 quant.cfg
amct_onnx calibration --model=model.onnx --save_path=output/model-int8 \
  --input_shape="$INPUT_SHAPE" --data_dir=calibration/images \
  --data_types=float32 --calibration_config=quant.cfg &&
atc --framework=5 --model=output/model-int8_deploy_model.onnx \
  --output=output/model-int8 --soc_version="$SOC" --input_shape="$INPUT_SHAPE"
```

AMCT 会同时输出 `output/model-int8_fake_quant_model.onnx`（CPU 精度仿真）和 `output/model-int8_deploy_model.onnx`（供 ATC 编译）。请在目标硬件（`Ascend910B2` 或 `Ascend310B4`）上用独立验证集对比浮点与 INT8 OM。

### 3. ONNX 工具与 MindStudio Probe（`/opt/onnx`）

镜像在 `PATH` 中直接提供 `onnx-python`、`msprobe`、`onnxsim` 和 `onnxslim`，并为 `/opt/onnx/bin/*` 下的 Python 控制台脚本自动注入 `-E` 以隔离 CANN 的 `PYTHONPATH`：

```bash
onnx-python -c 'import onnx; print(onnx.__version__)'
onnxsim model.onnx model-simplified.onnx
msprobe --help
```

*（如直接调用 `/opt/onnx/bin/python`，请加上 `-E` 忽略 CANN 的 `PYTHONPATH`。默认使用 ONNX Runtime CPU 执行提供程序与 MindStudio Probe 离线工具。）*

### 4. OM 基准测试（AIS Bench）

在已注册 Ascend Docker Runtime 且驱动兼容 CANN 8.5.0 的 ARM64 宿主机上运行（见 [AIS Bench 指南](https://gitee.com/ascend/tools/blob/master/ais-bench_workload/tool/ais_bench/README.md)）：

```bash
docker run --pull=never --rm --runtime=ascend -e ASCEND_VISIBLE_DEVICES=0 -e SSH_MODE=disabled \
  --mount "type=bind,source=$PWD/work,target=/work" "$IMAGE" \
  python3.11 -m ais_bench --model /work/output/model-int8.om --device 0
```

### 5. SSH 登录

容器入口先加载 CANN，再以默认 `key-only` 模式为 `SSH_USER`（默认 `root`）启动 `sshd`。以下示例仅在宿主机回环地址开放 SSH：

```bash
sudo install -d -m 0700 "$PWD/ssh"
sudo install -m 0600 "$HOME/.ssh/id_ed25519.pub" "$PWD/ssh/authorized_keys"
docker run --pull=never --rm -d -p 127.0.0.1:2222:22 \
  --mount "type=bind,source=$PWD/ssh,target=/root/.ssh,readonly" \
  --mount "type=bind,source=$PWD/work,target=/work" "$IMAGE" sleep infinity
ssh -p 2222 root@127.0.0.1
```

无需 SSH 时传入 `-e SSH_MODE=disabled`。

## 本地构建与测试

在联网的原生 ARM64 宿主机上按[根文档清单构建流程](../../README_zh.md#本地构建与烟测)构建并运行必过烟测（目标 `ascend-atc/8.5.0-910b-ubuntu22.04-py3.11`，平台 `linux/arm64`），或在仓库根目录直接 Docker 构建：

```bash
docker build --platform linux/arm64 -f src/ascend-atc/Dockerfile \
  -t ascend-atc:8.5.0-910b-ubuntu22.04-py3.11 .
```

必过烟测会检查 AMCT ACL、为 `Ascend910B2` 与 `Ascend310B4` 编译浮点及 INT8 OM、检查三套环境的 Python 工具、验证 `msprobe` 与 ONNX CPU 执行、检查 `ais_bench`、启动交互式 `zsh`，并验证加载 CANN 后的 root SSH 登录。
