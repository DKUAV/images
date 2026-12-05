# Luciole CANN 开发镜像

[English](README.md)

这个 `linux/amd64` 镜像继承 [Luciole CPU 开发环境](../luciole-cpu-dev/README_zh.md)，使用 Ubuntu 20.04 和 Python 3.11，包含公钥 SSH、zsh 和完整开发工具、x86 OpenCV、CPU 版 ONNX Runtime，以及两套 ARM64 C++ SDK。它增加了 CANN 8.5.0 x86 Toolkit 和 ATC、310B 算子包以及 ARM64 AscendCL 链接文件。

## 构建与启动

在原生 amd64 主机上使用[仓库构建命令](../../README_zh.md#2-校验构建与烟测)，从同一检出构建并烟测 CPU 父镜像和 CANN 镜像。

```bash
image-kit build luciole-cann-dev
```

需要本地构建 Compose 使用的标签时，先用默认标签构建 [CPU 镜像](../luciole-cpu-dev/README_zh.md#构建与启动)，再从仓库根目录执行以下命令。

```bash
docker build --platform linux/amd64 -f src/luciole-cann-dev/Dockerfile \
  -t ghcr.io/dkuav/luciole-cann-dev:8.5.0-310b-ubuntu20.04 .
cd src/luciole-cann-dev
docker compose up -d
docker compose exec app zsh
```

默认 CPU 基础镜像为 `ghcr.io/dkuav/luciole-cpu-dev:ubuntu20.04`。SSH 使用主机端口 `2225`。连接前将公钥添加到运行中容器的 `/home/luciole/.ssh/authorized_keys`。用 `docker compose stop` 停止容器，`docker compose down` 还会移除容器的可写文件系统。在 WSLg 上使用 `docker compose -f docker-compose.yml -f docker-compose.wslg.yml up -d`。

## 将 ONNX 转换为 310B 板卡的 OM

`atc` 在 x86 CPU 上运行，使用独立 Python 环境。开发 Python 继续提供 CPU 推理工具。在 ONNX 模型所在目录执行以下命令。

```bash
# 将烟测 SoC 换成实际目标板卡的完整 SoC 型号。
SOC=Ascend310B4
atc --model=model.onnx --framework=5 --output=model-310b --soc_version="$SOC"
```

动态输入可提供输入形状或相应的 ATC 动态形状参数。生成的 OM 应配合与目标 SoC 兼容的 CANN Runtime、驱动与固件使用。 [ATC SoC 参数](https://www.hiascend.com/document/detail/en/canncommercial/850/devaids/atctool/atlasatcparam_16_0036.html)

## 交叉编译 ARM64 应用

使用 [CPU 镜像的 ARM64 工具链](../luciole-cpu-dev/README_zh.md#arm64-交叉编译)。AscendCL 应用使用 `/usr/local/Ascend/cann/include` 中的头文件，链接 `/usr/local/Ascend/cann/devlib/aarch64/libascendcl.so` 链接桩。部署时关闭指向构建容器路径的 RPATH，由板端 CANN Runtime 提供真正的库。 [CANN 交叉编译指南](https://www.hiascend.com/doc_center/source/zh/canncommercial/850/softwareinst/instg/instg_0055.html)

必过烟测覆盖继承的开发环境、CPU OpenCV 和 ONNX Runtime、两套 ARM64 SDK 的交叉链接、ATC 实际生成 `Ascend310B4` OM，以及 ARM64 AscendCL 交叉链接。部署验收要在实际目标板运行 ARM64 应用和 OM。
