# Luciole CANN Development Image

[中文](README_zh.md)

This `linux/amd64` image inherits the [Luciole CPU development environment](../luciole-cpu-dev/README.md) on Ubuntu 20.04 with Python 3.11. It includes key-only SSH, zsh and the complete developer toolset, native OpenCV and CPU ONNX Runtime, and both ARM64 C++ SDKs. This image adds CANN 8.5.0 x86 Toolkit and ATC, the 310B operator package, and ARM64 AscendCL linker inputs.

## Build and start

Use the [repository build command](../../README.md#2-validate-build-and-test-an-image) on native amd64 to build and test the CPU parent and CANN image from one checkout.

```bash
image-kit build luciole-cann-dev
```

To build the Compose channel locally, first build the [CPU image](../luciole-cpu-dev/README.md#build-and-start) with its default tag. From the repository root, run the following.

```bash
docker build --platform linux/amd64 -f src/luciole-cann-dev/Dockerfile \
  -t ghcr.io/dkuav/luciole-cann-dev:8.5.0-310b-ubuntu20.04 .
cd src/luciole-cann-dev
docker compose up -d
docker compose exec app zsh
```

The default CPU base reference is `ghcr.io/dkuav/luciole-cpu-dev:ubuntu20.04`. SSH uses host port `2225`. Before connecting, add your public key to `/home/luciole/.ssh/authorized_keys` in the running container. Use `docker compose stop` to stop it. `docker compose down` also removes the writable filesystem. For WSLg, run `docker compose -f docker-compose.yml -f docker-compose.wslg.yml up -d`.

## Convert an ONNX model for a 310B board

`atc` runs on the x86 CPU and uses a dedicated Python environment. The installed developer Python continues to provide the CPU tools. Run the following from a directory containing your model.

```bash
# Replace the smoke-test SoC with the exact SoC of the target board.
SOC=Ascend310B4
atc --model=model.onnx --framework=5 --output=model-310b --soc_version="$SOC"
```

For models with dynamic inputs, provide the input shape or the applicable ATC dynamic-shape options. Deploy the OM with the CANN runtime, driver and firmware compatible with the selected SoC. [ATC SoC options](https://www.hiascend.com/document/detail/en/canncommercial/850/devaids/atctool/atlasatcparam_16_0036.html)

## Cross-compile an ARM64 application

Use the [CPU image's ARM64 toolchain](../luciole-cpu-dev/README.md#cross-compile-for-arm64). For AscendCL, include `/usr/local/Ascend/cann/include` and link the stub at `/usr/local/Ascend/cann/devlib/aarch64/libascendcl.so`. Disable the build-container RPATH for deployment and resolve the real library from the board's runtime. [CANN cross-compilation guide](https://www.hiascend.com/doc_center/source/en/canncommercial/850/softwareinst/instg/instg_0055.html)

The required smoke tests cover the inherited developer setup, CPU OpenCV and ONNX Runtime, ARM64 OpenCV and ONNX Runtime linking, actual ATC conversion for `Ascend310B4`, and ARM64 AscendCL linking. Run the ARM64 application and OM on the target board for deployment acceptance.
