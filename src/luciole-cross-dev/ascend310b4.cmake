# =============================================================================
# ascend310b4.cmake
# Cross-compile for Ascend310B4 with the Bionic GCC 8 toolchain
# Usage: cmake -S . -B build-bionic -DCMAKE_TOOLCHAIN_FILE=/opt/cross/targets/ascend310b4.cmake
# =============================================================================

# Select the GCC toolchain packaged for Ascend310B4
set(bionic_toolchain_dir aarch64-linux-gnu)
include("${CMAKE_CURRENT_LIST_DIR}/bionic-aarch64.cmake")
