# =============================================================================
# arm-gnu.cmake
# Configure the Arm GNU drivers for the selected distribution
# Usage: Include from a distribution's target file after selecting its paths
# =============================================================================

# Resolve the target packages beside the compiler
set(CMAKE_SYSTEM_NAME Linux)
set(CMAKE_SYSTEM_PROCESSOR aarch64)
get_filename_component(cross_sdk "${CMAKE_CURRENT_LIST_DIR}/.." ABSOLUTE)
if(NOT DEFINED CMAKE_SYSROOT)
  set(CMAKE_SYSROOT "${cross_sdk}/sysroots/${arm_target}")
endif()

# Use the host executables shipped by Arm
set(arm_prefix "${cross_sdk}/toolchains/${arm_tools}/bin/aarch64-none-linux-gnu")
set(CMAKE_C_COMPILER "${arm_prefix}-gcc")
set(CMAKE_CXX_COMPILER "${arm_prefix}-g++")
set(CMAKE_AR "${arm_prefix}-ar")
set(CMAKE_RANLIB "${arm_prefix}-ranlib")
set(CMAKE_STRIP "${arm_prefix}-strip")

# Prefer distribution startup files and the matching C++ headers and runtime
set(arm_flags "-B${CMAKE_SYSROOT}/${arm_libdir}/")
set(CMAKE_C_FLAGS_INIT "${arm_flags} ${arm_include_flags}")
set(CMAKE_CXX_FLAGS_INIT "${arm_flags} -nostdinc++ -isystem ${CMAKE_SYSROOT}/usr/include/c++/${arm_cxx_version} -isystem ${CMAKE_SYSROOT}/${arm_cxx_config} ${arm_include_flags}")

# Restrict dependency lookup to the selected target
list(APPEND CMAKE_FIND_ROOT_PATH
  "${CMAKE_SYSROOT}/opt/third_party/opencv"
  "${CMAKE_SYSROOT}/opt/third_party/googletest"
)
set(CMAKE_FIND_ROOT_PATH_MODE_PROGRAM NEVER)
set(CMAKE_FIND_ROOT_PATH_MODE_LIBRARY ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_INCLUDE ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_PACKAGE ONLY)
