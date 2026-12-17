#!/bin/bash
# Build runtime libraries for existing ARM64 binaries as root in a separate stage.
set -euo pipefail

work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
cd "$work"
mkdir -p /opt/compat/lib
tar -xf /sources/onnxruntime.tgz onnxruntime-linux-aarch64-1.18.1/lib/libonnxruntime.so.1.18.1
install -m 0755 onnxruntime-linux-aarch64-1.18.1/lib/libonnxruntime.so.1.18.1 /opt/compat/lib/

tar -xf /sources/spdlog.tar.gz
cmake -S spdlog-1.11.0 -B spdlog-build -DCMAKE_BUILD_TYPE=Release -DSPDLOG_BUILD_SHARED=ON
cmake --build spdlog-build --parallel 4 --target spdlog
install -m 0755 spdlog-build/libspdlog.so.1.11 /opt/compat/lib/

tar -xf /sources/hiredis.tar.gz
cmake -S hiredis-1.0.2 -B hiredis-build -DCMAKE_BUILD_TYPE=Release -DDISABLE_TESTS=ON
cmake --build hiredis-build --parallel 4 --target hiredis
install -m 0755 hiredis-build/libhiredis.so.1.0.0 /opt/compat/lib/

tar -xf /sources/console_bridge.tar.gz
cmake -S console_bridge-0.4.4 -B build -DCMAKE_INSTALL_LIBDIR=lib
cmake --build build --target console_bridge
install -m 0755 build/lib/libconsole_bridge.so.0.4 /opt/compat/lib/

python3 -m tarfile -e /sources/boost.tar.bz2 .
cd boost_1_65_0
./bootstrap.sh --without-libraries=python,mpi,graph_parallel
./b2 -j4 variant=release link=shared threading=multi --layout=system \
    cxxflags="-std=gnu++14 -include limits -include cstdint -include memory" stage
# Leave the unversioned linker names and headers to the distribution packages.
install -m 0755 stage/lib/libboost_*.so.1.65.0 /opt/compat/lib/
