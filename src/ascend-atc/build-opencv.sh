#!/bin/bash
# Build the ATC C++ modules as root in each Ubuntu builder.
set -euo pipefail

tar -xzf /sources/opencv-4.9.0.tar.gz -C /tmp
cmake -S /tmp/opencv-4.9.0 -B /tmp/build -G Ninja \
    -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_LIBDIR=lib \
    -DBUILD_SHARED_LIBS=ON -DBUILD_LIST=core,imgproc,imgcodecs \
    -DBUILD_TESTS=OFF -DBUILD_PERF_TESTS=OFF -DBUILD_opencv_apps=OFF \
    -DWITH_IPP=OFF -DWITH_ITT=OFF -DWITH_OPENEXR=OFF -DWITH_OPENJPEG=OFF \
    -DOPENCV_CONFIG_INSTALL_PATH=lib/cmake/opencv4 -DOPENCV_GENERATE_PKGCONFIG=ON "$@"
cmake --build /tmp/build --parallel 4
DESTDIR=/export cmake --install /tmp/build --strip
