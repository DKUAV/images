# =============================================================================
# openeuler22.03-aarch64-gcc10.cmake
# Cross-compile for openEuler 22.03 LTS SP4 ARM64
# Usage: cmake -S . -B build -DCMAKE_TOOLCHAIN_FILE=/opt/cross/targets/openeuler22.03-aarch64-gcc10.cmake
# =============================================================================

# Locate openEuler's GCC headers and 64-bit libraries
set(arm_target openeuler22.03-aarch64)
set(arm_tools aarch64-linux-gnu-openeuler-gcc10)
set(arm_libdir usr/lib64)
set(arm_cxx_version 10.3.1)
set(arm_cxx_config usr/include/c++/10.3.1/aarch64-linux-gnu)
include("${CMAKE_CURRENT_LIST_DIR}/arm-gnu.cmake")
