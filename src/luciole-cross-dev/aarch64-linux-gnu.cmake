# =============================================================================
# aarch64-linux-gnu.cmake
# Cross-compile Linux ARM64 applications with the bundled SDKs
# Usage: cmake -S . -B build-arm64 -DCMAKE_TOOLCHAIN_FILE=/opt/toolchains/aarch64-linux-gnu.cmake
# =============================================================================

# Select the Linux ARM64 target
set(CMAKE_SYSTEM_NAME Linux)
set(CMAKE_SYSTEM_PROCESSOR aarch64)

# Use the container's cross-compiler drivers
set(CMAKE_C_COMPILER aarch64-linux-gnu-gcc)
set(CMAKE_CXX_COMPILER aarch64-linux-gnu-g++)

# Include the bundled SDKs in target-only package searches
set(CMAKE_FIND_ROOT_PATH /usr/aarch64-linux-gnu /opt/opencv/aarch64 /opt/gtest/aarch64)
set(CMAKE_FIND_ROOT_PATH_MODE_PROGRAM NEVER)
set(CMAKE_FIND_ROOT_PATH_MODE_LIBRARY ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_INCLUDE ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_PACKAGE ONLY)
