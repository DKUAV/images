#!/bin/bash
# Cross-build a self-contained ARM64 CPU OpenCV C++ distribution as root.
set -euo pipefail

toolchain_file=${1:-/opt/toolchains/aarch64-linux-gnu.cmake}
install_prefix=${2:-/opt/opencv/aarch64}
work_dir=$(mktemp -d)
trap 'rm -rf -- "$work_dir"' EXIT
mkdir "$work_dir/source"
tar -xzf /tmp/opencv-4.9.0.tar.gz -C "$work_dir/source" --strip-components=1

cmake -S "$work_dir/source" -B "$work_dir/build" -G Ninja \
    "-DCMAKE_TOOLCHAIN_FILE=$toolchain_file" \
    -DCMAKE_BUILD_TYPE=Release "-DCMAKE_INSTALL_PREFIX=$install_prefix" \
    -DBUILD_LIST=calib3d,core,dnn,features2d,flann,imgcodecs,imgproc,ml,objdetect,photo,stitching,video,videoio \
    -DBUILD_SHARED_LIBS=ON -DBUILD_TESTS=OFF -DBUILD_PERF_TESTS=OFF \
    -DBUILD_EXAMPLES=OFF -DBUILD_opencv_apps=OFF -DBUILD_JAVA=OFF \
    -DBUILD_opencv_python2=OFF -DBUILD_opencv_python3=OFF \
    -DBUILD_JPEG=ON -DBUILD_PNG=ON -DBUILD_TIFF=ON -DBUILD_WEBP=ON -DBUILD_ZLIB=ON \
    -DWITH_ADE=OFF -DWITH_CUDA=OFF -DWITH_FFMPEG=OFF -DWITH_GSTREAMER=OFF \
    -DWITH_GTK=OFF -DWITH_IPP=OFF -DWITH_ITT=OFF -DWITH_JASPER=OFF \
    -DWITH_LAPACK=OFF -DWITH_OPENCL=OFF -DWITH_OPENEXR=OFF -DWITH_QT=OFF \
    -DWITH_TBB=OFF -DWITH_V4L=OFF -DWITH_VTK=OFF
cmake --build "$work_dir/build" --parallel 4
cmake --install "$work_dir/build" --strip

# Preserve the notices for OpenCV and the bundled WebP codec.
license_dir=${DESTDIR:-}${install_prefix}/share/licenses/opencv4
install -D -m 0644 "$work_dir/source/LICENSE" "$license_dir/LICENSE"
install -m 0644 "$work_dir/source/3rdparty/libwebp/COPYING" "$license_dir/libwebp-COPYING"
