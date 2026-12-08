#!/bin/bash
# Run a staged Bionic tool with its host libraries.
set -euo pipefail

toolchain=$(cd "$(dirname "$0")/.." && pwd)
program=$(basename "$0")
export LD_LIBRARY_PATH="$toolchain/usr/lib/x86_64-linux-gnu"
case "$program" in
    aarch64-linux-gnu-gcc|aarch64-linux-gnu-g++)
        gcc_major=$(<"$toolchain/compiler-major")
        exec "$toolchain/usr/bin/$program-$gcc_major" \
            "-B$toolchain/usr/lib/gcc-cross/aarch64-linux-gnu/$gcc_major/" \
            "-B$toolchain/usr/aarch64-linux-gnu/bin/" "$@"
        ;;
    *)
        exec "$toolchain/usr/bin/$program" "$@"
        ;;
esac
