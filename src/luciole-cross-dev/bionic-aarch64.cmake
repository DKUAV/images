# =============================================================================
# bionic-aarch64.cmake
# Set the common sysroot and package searches for Bionic ARM64 toolchains
# Usage: set(bionic_toolchain_dir aarch64-linux-gnu) before including this file
# =============================================================================

# Select the Linux ARM64 target
set(CMAKE_SYSTEM_NAME Linux)
set(CMAKE_SYSTEM_PROCESSOR aarch64)

# Resolve the compiler and target files alongside the target profiles
get_filename_component(cross_sdk "${CMAKE_CURRENT_LIST_DIR}/.." ABSOLUTE)
set(bionic_toolchain "${cross_sdk}/toolchains/${bionic_toolchain_dir}")
set(CMAKE_C_COMPILER "${bionic_toolchain}/bin/aarch64-linux-gnu-gcc")
set(CMAKE_CXX_COMPILER "${bionic_toolchain}/bin/aarch64-linux-gnu-g++")
set(CMAKE_AR "${bionic_toolchain}/bin/aarch64-linux-gnu-ar")
set(CMAKE_RANLIB "${bionic_toolchain}/bin/aarch64-linux-gnu-ranlib")
set(CMAKE_STRIP "${bionic_toolchain}/bin/aarch64-linux-gnu-strip")
if(NOT DEFINED CMAKE_SYSROOT)
  set(CMAKE_SYSROOT "${cross_sdk}/sysroots/ubuntu18.04-aarch64")
endif()

# Prefer the sysroot's multiarch startup objects and target libraries
set(CMAKE_C_FLAGS_INIT "-B${CMAKE_SYSROOT}/usr/lib/aarch64-linux-gnu/")
set(CMAKE_CXX_FLAGS_INIT "-B${CMAKE_SYSROOT}/usr/lib/aarch64-linux-gnu/")

# Locate SDK-built packages under their target install prefixes
list(APPEND CMAKE_FIND_ROOT_PATH
  "${CMAKE_SYSROOT}/opt/third_party/opencv"
  "${CMAKE_SYSROOT}/opt/third_party/googletest"
)
set(CMAKE_FIND_ROOT_PATH_MODE_PROGRAM NEVER)
set(CMAKE_FIND_ROOT_PATH_MODE_LIBRARY ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_INCLUDE ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_PACKAGE ONLY)
