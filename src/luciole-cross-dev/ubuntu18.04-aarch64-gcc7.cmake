# =============================================================================
# ubuntu18.04-aarch64-gcc7.cmake
# Cross-compile for Ubuntu 18.04 ARM64 with the Bionic GCC 7 toolchain
# Usage: cmake -S . -B build-bionic-gcc7 -DCMAKE_TOOLCHAIN_FILE=/opt/cross/targets/ubuntu18.04-aarch64-gcc7.cmake
# =============================================================================

# Select the GCC 7 toolchain for projects that require it
set(bionic_toolchain_dir aarch64-linux-gnu-gcc7)
include("${CMAKE_CURRENT_LIST_DIR}/bionic-aarch64.cmake")
