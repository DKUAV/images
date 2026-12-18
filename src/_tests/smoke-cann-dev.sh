#!/bin/bash
# Exercise the x86 compiler and ARM64 AscendCL SDK without an NPU.

source "$(dirname "${BASH_SOURCE[0]}")/cpu-dev-onnx.sh" || exit 1

compile_310b() {
    atc --model=relu.onnx --framework=5 --output=relu-310b \
        --soc_version=Ascend310B4 --input_shape='x:1,16,8,8' && test -s relu-310b.om
}

cross_link_acl() {
    local build_dir="$1" toolchain_file="$2" cann_root="$3"
    cmake -S . -B "$build_dir" -G Ninja \
        "-DCMAKE_TOOLCHAIN_FILE=$toolchain_file" "-DCANN_ROOT=$cann_root" \
        -DCMAKE_SKIP_RPATH=ON && cmake --build "$build_dir" &&
        readelf -h "$build_dir/acl-arm64" | grep 'Machine:.*AArch64' &&
        readelf -d "$build_dir/acl-arm64" | grep 'Shared library:.*libascendcl.so'
}

work_dir=$(mktemp -d) || exit 1
trap 'rm -rf -- "$work_dir"' EXIT
cd "$work_dir" || exit 1
write_relu_model || exit 1
cat > acl.cc <<'CPP'
/** @file acl.cc
 *  @brief Cross-link an AscendCL application against the ARM64 linker stub.
 */
#include <acl/acl.h>

/** @brief Initialize AscendCL when executed with the real board runtime. */
int main() { return aclInit(nullptr) == ACL_SUCCESS ? 0 : 1; }
CPP
cat > CMakeLists.txt <<'CMAKE'
# =============================================================================
# CMakeLists.txt
# Link an ARM64 program against the AscendCL SDK
# Usage: cmake -S . -B arm64 -DCANN_ROOT=/usr/local/Ascend/cann
#          -DCMAKE_TOOLCHAIN_FILE=/opt/toolchains/aarch64-linux-gnu.cmake
# =============================================================================
cmake_minimum_required(VERSION 3.16)
project(ascendcl_arm64_probe LANGUAGES CXX)

add_executable(acl-arm64 acl.cc)
target_include_directories(acl-arm64 PRIVATE "${CANN_ROOT}/include")
target_link_libraries(acl-arm64 PRIVATE "${CANN_ROOT}/devlib/aarch64/libascendcl.so")
CMAKE

header "CANN 8.5.0 compilation"
assert_cmd_contains "CANN release" cann-8.5.0 readlink -f /usr/local/Ascend/cann
assert_cmd "ATC creates a ReLU OM for Ascend310B4" compile_310b
assert_cmd "CMake cross-links an ARM64 AscendCL application" cross_link_acl \
    arm64 /opt/toolchains/aarch64-linux-gnu.cmake /usr/local/Ascend/cann
assert_cmd "Bionic GCC cross-links against the AscendCL stub in its sysroot" cross_link_acl \
    bionic /opt/cross/targets/ascend310b4.cmake \
    /opt/cross/sysroots/ubuntu18.04-aarch64/usr/local/Ascend/cann
for profile in ubuntu18.04-aarch64-gcc7 ubuntu18.04-aarch64-gcc8 ubuntu20.04-aarch64-gcc9 \
        ubuntu22.04-aarch64-gcc11 openeuler22.03-aarch64-gcc10; do
    sdk=/opt/cross/sysroots/${profile%-gcc*}/usr/local/Ascend/cann
    for input in include devlib/aarch64/libascendcl.so; do
        assert_cmd "$profile shares $input" test "$sdk/$input" -ef "/usr/local/Ascend/cann/$input"
    done
    assert_cmd "$profile links AscendCL" cross_link_acl "$profile" "/opt/cross/targets/$profile.cmake" "$sdk"
done
assert_cmd "ATC Python dependencies resolve consistently" /opt/cann-python/bin/python -m pip check
assert_cmd_contains "Developer Python remains active after ATC" /opt/dev/bin/python3 command -v python3

smoke_summary
