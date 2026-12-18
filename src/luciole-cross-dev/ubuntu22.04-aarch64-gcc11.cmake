# =============================================================================
# ubuntu22.04-aarch64-gcc11.cmake
# Cross-compile for Ubuntu 22.04 ARM64
# Usage: cmake -S . -B build -DCMAKE_TOOLCHAIN_FILE=/opt/cross/targets/ubuntu22.04-aarch64-gcc11.cmake
# =============================================================================

# Locate Jammy multiarch headers and libraries
set(arm_target ubuntu22.04-aarch64)
set(arm_tools aarch64-linux-gnu-gcc11)
set(arm_libdir usr/lib/aarch64-linux-gnu)
set(arm_cxx_version 11)
set(arm_cxx_config usr/include/aarch64-linux-gnu/c++/11)
set(arm_include_flags "-isystem =/usr/include/aarch64-linux-gnu")
include("${CMAKE_CURRENT_LIST_DIR}/arm-gnu.cmake")
