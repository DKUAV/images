#!/bin/bash
# Stage a Bionic cross toolchain and optionally its ARM64 sysroot as root.
set -euo pipefail

gcc_major=$1
toolchain=$2
sysroot=${3:-}
work_dir=$(mktemp -d)
trap 'rm -rf -- "$work_dir"' EXIT

mkdir -p "$toolchain/bin"
printf '%s\n' "$gcc_major" > "$toolchain/compiler-major"
for tool in g++ ar ranlib strip; do
    ln -s aarch64-linux-gnu-gcc "$toolchain/bin/aarch64-linux-gnu-$tool"
done
dpkg-query -L "gcc-$gcc_major-aarch64-linux-gnu" "g++-$gcc_major-aarch64-linux-gnu" \
    "cpp-$gcc_major-aarch64-linux-gnu" binutils-aarch64-linux-gnu \
    "libgcc-$gcc_major-dev-arm64-cross" "libstdc++-$gcc_major-dev-arm64-cross" \
    libgcc1-arm64-cross libstdc++6-arm64-cross libisl19 libmpc3 libmpfr6 libgmp10 \
    > "$work_dir/toolchain-files"
while IFS= read -r path; do
    if [[ -f "$path" || -L "$path" ]]; then
        printf '%s\0' "$path"
    fi
done < "$work_dir/toolchain-files" | xargs -0 cp -a --parents -t "$toolchain"

roots=("$toolchain")
if [[ -n "$sysroot" ]]; then
    # Download ARM64 packages without installing them in the amd64 build stage.
    mkdir -p "$sysroot"
    dpkg --add-architecture arm64
    sed -i 's/^deb /deb [arch=amd64] /' /etc/apt/sources.list
    for suite in bionic bionic-updates bionic-security; do
        printf 'deb [arch=arm64] https://ports.ubuntu.com/ubuntu-ports %s main universe\n' "$suite"
    done > /etc/apt/sources.list.d/bionic-arm64.list
    apt-get update
    (
        cd "$work_dir"
        apt-get download libc6:arm64 libc6-dev:arm64 linux-libc-dev:arm64 \
            libgcc1:arm64 libstdc++6:arm64 libstdc++-8-dev:arm64
        for package in *.deb; do
            dpkg-deb -x "$package" "$sysroot"
        done
    )
    roots+=("$sysroot")
fi

# Resolve absolute package symlinks within their staged filesystem.
for root in "${roots[@]}"; do
    find "$root" -type l -lname '/*' -print0 > "$work_dir/absolute-links"
    while IFS= read -r -d '' link; do
        destination=$(readlink "$link")
        relative=$(realpath -ms --relative-to="$(dirname "$link")" "$root$destination")
        ln -sfn "$relative" "$link"
    done < "$work_dir/absolute-links"
done
rm -rf /var/lib/apt/lists/*
