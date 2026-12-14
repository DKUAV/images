#!/bin/bash
# Add the matching Qt module and private compatibility libraries only.
set -euo pipefail

cd /
for package in /rpms/qt5-*.rpm; do
    rpm2cpio "$package" | cpio -idmu
done

compat=/opt/qt-webengine
mkdir -p "$compat"
cd "$compat"
for package in /rpms/{libicu,libvpx,re2}-*.rpm; do
    rpm2cpio "$package" | cpio -idmu './usr/lib64/*.so.*' './usr/share/licenses/*'
done
echo "$compat/usr/lib64" > /etc/ld.so.conf.d/qt-webengine.conf
ldconfig
deps=$(ldd -r /usr/lib64/libQt5WebEngineCore.so.5)
if grep -E 'not found|undefined symbol' <<< "$deps"; then
    exit 1
fi
