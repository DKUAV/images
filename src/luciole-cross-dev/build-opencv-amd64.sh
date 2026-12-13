#!/bin/bash
# Build the native OpenCV 4.9 C++ SDK and its contrib modules.
set -euo pipefail

work_dir=$(mktemp -d)
trap 'rm -rf -- "$work_dir"' EXIT
mkdir "$work_dir/opencv" "$work_dir/contrib" "$work_dir/ogre"
tar -xzf /tmp/opencv-4.9.0.tar.gz -C "$work_dir/opencv" --strip-components=1
tar -xzf /tmp/opencv-contrib-4.9.0.tar.gz -C "$work_dir/contrib" --strip-components=1

# Focal's OGRE CMake exports reference a static archive omitted by its package.
cat > "$work_dir/ogre/OGREConfig.cmake" <<'CMAKE'
# =============================================================================
# OGREConfig.cmake
# Expose the Focal OgreBites pkg-config target to the OpenCV ovis module
# Usage: cmake -S . -B build -DOGRE_DIR=/path/to/this/directory
# =============================================================================
find_package(PkgConfig REQUIRED)
pkg_check_modules(OGRE REQUIRED IMPORTED_TARGET GLOBAL "OGRE-Bites>=1.11.5")
pkg_check_modules(OGRE_RENDERING REQUIRED IMPORTED_TARGET GLOBAL OGRE-Overlay OGRE-RTShaderSystem)
set(OGRE_LIBRARIES PkgConfig::OGRE PkgConfig::OGRE_RENDERING)
CMAKE

# Use Focal's CMake to build the upstream sources and bundled dependencies.
/usr/bin/cmake -S "$work_dir/opencv" -B "$work_dir/build" -G Ninja \
    -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=/opt/opencv/4.9 \
    -DCMAKE_INSTALL_LIBDIR=lib -DOPENCV_EXTRA_MODULES_PATH="$work_dir/contrib/modules" \
    -DOGRE_DIR="$work_dir/ogre" -DOPENCV_DOWNLOAD_PATH=/var/cache/opencv-downloads \
    -DOPENCV_DOWNLOAD_TRIES_LIST='1;2;3' \
    -DBUILD_SHARED_LIBS=ON -DBUILD_TESTS=OFF -DBUILD_PERF_TESTS=OFF \
    -DBUILD_EXAMPLES=OFF -DBUILD_opencv_apps=OFF -DBUILD_JAVA=OFF \
    -DBUILD_opencv_python3=OFF -DWITH_CUDA=OFF -DWITH_IPP=OFF \
    -DOPENCV_GENERATE_PKGCONFIG=ON \
    -DWITH_QT=ON -DWITH_VTK=ON
/usr/bin/cmake --build "$work_dir/build" --parallel 4 --target opencv_ovis
/usr/bin/cmake --build "$work_dir/build" --parallel 4
/usr/bin/cmake --install "$work_dir/build" --strip

license_dir=/opt/opencv/4.9/share/licenses/opencv4
install -D -m 0644 "$work_dir/opencv/LICENSE" "$license_dir/LICENSE"
install -m 0644 "$work_dir/contrib/LICENSE" "$license_dir/contrib-LICENSE"
