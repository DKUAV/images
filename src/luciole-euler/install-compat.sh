#!/bin/bash
# Build runtime libraries for existing ARM64 binaries as root in a separate stage.
set -euo pipefail

work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
cd "$work"
mkdir -p /opt/compat/lib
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
