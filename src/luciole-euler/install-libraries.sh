#!/bin/bash
# Build the C++ and multimedia packages missing from the SP4 repositories.
set -euo pipefail

work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
cd "$work"
for archive in /sources/*.tar.*; do
    tar -xf "$archive"
done

install_library() {
    local src=$1
    shift
    cmake -S "$src" -B "$src/build" -G Ninja -DCMAKE_BUILD_TYPE=Release \
        -DBUILD_SHARED_LIBS=ON "$@"
    cmake --build "$src/build" --parallel 3 --target install
}

install_library pugixml-1.15
install_library libpqxx-7.9.2 -DSKIP_BUILD_TEST=ON
mkdir -p cpprestsdk-2.10.19/Release/libs/websocketpp
cp -r websocketpp-0.8.2/. cpprestsdk-2.10.19/Release/libs/websocketpp/
install_library cpprestsdk-2.10.19 -DWERROR=OFF -DBUILD_TESTS=OFF -DBUILD_SAMPLES=OFF

# Use system Python and GTK for Meld. Keep the system-owned GStreamer plugins.
meson setup meld-build meld-3.22.2 --prefix=/usr
ninja -C meld-build install
export PATH="/usr/lib64/qt5/bin:$PATH"
# SP4 packages gst-plugins-base 1.18.4 with a newer GLib. Its atomic
# operations require non-volatile storage, as in the upstream 1.19 Qt plugin.
sed -i 's/static volatile gsize/static gsize/g' gst-plugins-good-1.18.4/ext/qt/*.cc
meson setup good gst-plugins-good-1.18.4 --prefix=/usr --libdir=lib64 \
    -Dauto_features=disabled -Dqt5=enabled -Dtests=disabled -Dexamples=disabled
ninja -C good -j4 ext/qt/libgstqmlgl.so
install -m 0755 good/ext/qt/libgstqmlgl.so /usr/lib64/gstreamer-1.0/
meson setup ugly gst-plugins-ugly-1.18.4 --prefix=/usr --libdir=lib64 \
    -Dx264=enabled -Dtests=disabled
ninja -C ugly -j4 install
install -Dm0644 gst-plugins-ugly-1.18.4/COPYING /usr/share/licenses/gst-plugins-ugly/COPYING

printf '%s\n' /usr/local/lib /usr/local/lib64 /usr/local/Poco/lib > /etc/ld.so.conf.d/local-dev.conf
ldconfig
gst-inspect-1.0 qmlglsink
gst-inspect-1.0 x264enc
