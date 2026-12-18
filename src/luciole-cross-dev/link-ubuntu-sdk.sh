#!/bin/bash
# Expose the installed Focal and Bionic SDKs under versioned paths as root.
set -euo pipefail

cd /opt/cross
ln -s aarch64-linux-gnu toolchains/aarch64-linux-gnu-gcc8
ln -s ascend310b4.cmake targets/ubuntu18.04-aarch64-gcc8.cmake

bin=toolchains/aarch64-linux-gnu-gcc9/bin
root=sysroots/ubuntu20.04-aarch64
mkdir -p "$bin" "$root/usr" "$root/opt/third_party"
for tool in gcc g++ ar as ld nm objcopy objdump ranlib readelf strip; do
    ln -s "/usr/bin/aarch64-linux-gnu-$tool" "$bin/"
done
ln -s /usr/aarch64-linux-gnu "$root/usr/"
ln -s aarch64-linux-gnu/include "$root/usr/include"
ln -s aarch64-linux-gnu/lib "$root/usr/lib"
ln -s usr/lib "$root/lib"
ln -s /opt/opencv/aarch64 "$root/opt/third_party/opencv"
ln -s /opt/gtest/aarch64 "$root/opt/third_party/googletest"
