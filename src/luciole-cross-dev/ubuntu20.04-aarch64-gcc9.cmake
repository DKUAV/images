# =============================================================================
# ubuntu20.04-aarch64-gcc9.cmake
# Cross-compile for Ubuntu 20.04 ARM64
# Usage: cmake -S . -B build -DCMAKE_TOOLCHAIN_FILE=/opt/cross/targets/ubuntu20.04-aarch64-gcc9.cmake
# =============================================================================

# Use the packaged Focal compiler and SDK through the common layout
set(CMAKE_SYSTEM_NAME Linux)
set(CMAKE_SYSTEM_PROCESSOR aarch64)
get_filename_component(cross_sdk "${CMAKE_CURRENT_LIST_DIR}/.." ABSOLUTE)
set(focal_bin "${cross_sdk}/toolchains/aarch64-linux-gnu-gcc9/bin")
set(CMAKE_C_COMPILER "${focal_bin}/aarch64-linux-gnu-gcc")
set(CMAKE_CXX_COMPILER "${focal_bin}/aarch64-linux-gnu-g++")
if(NOT DEFINED CMAKE_SYSROOT)
  set(CMAKE_SYSROOT "${cross_sdk}/sysroots/ubuntu20.04-aarch64")
endif()

# Resolve the cross packages through their existing installation paths
set(CMAKE_FIND_ROOT_PATH
  "${CMAKE_SYSROOT}/usr/aarch64-linux-gnu"
  "${CMAKE_SYSROOT}/opt/third_party/opencv"
  "${CMAKE_SYSROOT}/opt/third_party/googletest"
)
set(CMAKE_FIND_ROOT_PATH_MODE_PROGRAM NEVER)
set(CMAKE_FIND_ROOT_PATH_MODE_LIBRARY ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_INCLUDE ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_PACKAGE ONLY)
