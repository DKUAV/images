#!/bin/bash
# Build only the two requested ROS C++ bridges against the native OpenCV.
set -euo pipefail

work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
cd "$work"
tar -xf /sources/rosconsole_bridge.tar.gz
tar -xf /sources/vision_opencv.tar.gz
printf '%s\n' /opt/opencv/4.9/lib /opt/ros/noetic/lib > /etc/ld.so.conf.d/vision.conf
ldconfig

export ROS_PYTHON_VERSION=3
export PYTHONPATH=/opt/ros/noetic/lib/python3.9/site-packages:/opt/ros/noetic/lib/python3/dist-packages
# The upstream Python extension targets the distribution's Boost.Python ABI.
sed -i 's/^if(NOT ANDROID)/if(FALSE)/; /^catkin_python_setup()/d' \
    vision_opencv-1.16.2/cv_bridge/{,src/}CMakeLists.txt
for src in rosconsole_bridge-0.5.5 vision_opencv-1.16.2/cv_bridge; do
    cmake -S "$src" -B "$src/build" -DCMAKE_BUILD_TYPE=Release \
        -DPYTHON_EXECUTABLE=/usr/bin/python3 -DCATKIN_ENABLE_TESTING=OFF \
        -DCMAKE_INSTALL_PREFIX=/opt/ros/noetic
    cmake --build "$src/build" --parallel 4 --target install
done
ldconfig
