#!/bin/bash
# Extract a pinned Arm GNU compiler and target packages as root on amd64.
set -euo pipefail

target=$1
toolchain=/opt/cross/toolchains/$2
sysroot=/opt/cross/sysroots/$target
mkdir -p "$toolchain" "$sysroot"
# Omit the generic Arm libc so every link uses the distribution's sysroot.
tar -xJf "/packages/$target.tar.xz" -C "$toolchain" --strip-components=1 \
    --exclude='*/aarch64-none-linux-gnu/libc' --exclude='*/share/doc'

cd "$sysroot"
case "$target" in
    ubuntu22.04-aarch64)
        for package in /packages/*.deb; do
            dpkg-deb -x "$package" .
        done
        libdir=usr/lib/aarch64-linux-gnu
        ;;
    openeuler22.03-aarch64)
        for package in /packages/*.rpm; do
            bsdtar -xf "$package"
        done
        libdir=usr/lib64
        ;;
esac
# Keep absolute package links inside the target filesystem.
find . -type l -lname '/*' -print0 | while IFS= read -r -d '' link; do
    relative=$(realpath -ms --relative-to="$(dirname "$link")" ".$(readlink "$link")")
    ln -sfn "$relative" "$link"
done
ln -s libstdc++.so.6 "$libdir/libstdc++.so"
