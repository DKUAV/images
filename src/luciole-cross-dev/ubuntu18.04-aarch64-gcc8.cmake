# =============================================================================
# ubuntu18.04-aarch64-gcc8.cmake
# Cross-compile for Ubuntu 18.04 ARM64 with the Bionic GCC 8 toolchain
# Usage: cmake -S . -B build-bionic -DCMAKE_TOOLCHAIN_FILE=/opt/cross/targets/ubuntu18.04-aarch64-gcc8.cmake
# =============================================================================

# Select the GCC 8 toolchain for the shared Bionic sysroot
set(bionic_toolchain_dir aarch64-linux-gnu-gcc8)
include("${CMAKE_CURRENT_LIST_DIR}/bionic-aarch64.cmake")
