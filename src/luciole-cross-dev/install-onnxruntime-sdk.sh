#!/bin/bash
# Install the CPU SDK headers and both Linux architecture libraries as root.
set -euo pipefail

work_dir=$(mktemp -d)
trap 'rm -rf -- "$work_dir"' EXIT
unzip -q /tmp/onnxruntime.nupkg 'build/native/include/*.h' LICENSE ThirdPartyNotices.txt \
    'runtimes/linux-x64/native/libonnxruntime.so' \
    'runtimes/linux-arm64/native/libonnxruntime.so' -d "$work_dir"
for arch in x86_64 aarch64; do
    install -d "/opt/onnxruntime/$arch/lib"
    cp -a "$work_dir/build/native/include" "/opt/onnxruntime/$arch/include"
    ln -s libonnxruntime.so.1.18.1 "/opt/onnxruntime/$arch/lib/libonnxruntime.so"
done
install -m 0644 "$work_dir/LICENSE" "$work_dir/ThirdPartyNotices.txt" /opt/onnxruntime
install -m 0755 "$work_dir/runtimes/linux-x64/native/libonnxruntime.so" \
    /opt/onnxruntime/x86_64/lib/libonnxruntime.so.1.18.1
install -m 0755 "$work_dir/runtimes/linux-arm64/native/libonnxruntime.so" \
    /opt/onnxruntime/aarch64/lib/libonnxruntime.so.1.18.1
printf '%s\n' /opt/onnxruntime/x86_64/lib > /etc/ld.so.conf.d/onnxruntime.conf
