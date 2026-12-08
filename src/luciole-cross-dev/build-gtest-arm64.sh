#!/bin/bash
# Cross-build the ARM64 GoogleTest SDK as root.
set -euo pipefail

toolchain_file=${1:-/opt/toolchains/aarch64-linux-gnu.cmake}
install_prefix=${2:-/opt/gtest/aarch64}
work_dir=$(mktemp -d)
trap 'rm -rf -- "$work_dir"' EXIT
mkdir "$work_dir/source"
tar -xzf /tmp/googletest.tar.gz -C "$work_dir/source" --strip-components=1

cmake -S "$work_dir/source" -B "$work_dir/build" -G Ninja \
    "-DCMAKE_TOOLCHAIN_FILE=$toolchain_file" \
    -DCMAKE_BUILD_TYPE=Release "-DCMAKE_INSTALL_PREFIX=$install_prefix" \
    -DCMAKE_INSTALL_LIBDIR=lib -DBUILD_SHARED_LIBS=OFF -DBUILD_GMOCK=OFF -DINSTALL_GTEST=ON
cmake --build "$work_dir/build" --parallel 4
cmake --install "$work_dir/build"
install -D -m 0644 "$work_dir/source/LICENSE" "${DESTDIR:-}${install_prefix}/share/licenses/googletest/LICENSE"
