#!/bin/bash
# Add the ARM64 utilities missing from the distribution.
set -euo pipefail

cd /usr/local/bin
for tool in fd bat rg; do
    tar -xf "/tools/$tool.tar.gz" --wildcards --strip-components=1 "*/$tool"
done
install -m 0755 /tools/gosu gosu

# Keep a single unavailable GNU mirror from blocking build and digest export.
archive=$(mktemp)
trap 'rm -f -- "$archive"' EXIT
download_parallel() {
    local mirror sha256=b4b28f475f8cff8bb6ed4b03cc5a67041f18fc73fa256923b23181b56afdb2cb
    for mirror in https://mirror.csclub.uwaterloo.ca/gnu https://ftpmirror.gnu.org https://mirrors.huaweicloud.com/gnu; do
        if wget -nv --timeout=15 --tries=2 -O "$archive" "$mirror/parallel/parallel-20250522.tar.bz2" &&
            echo "$sha256  $archive" | sha256sum -c -; then
            return 0
        fi
    done
    echo "Failed to download a verified GNU Parallel 20250522 archive" >&2
    return 1
}
download_parallel
tar -xf "$archive" --strip-components=2 parallel-20250522/src/{parallel,sem,env_parallel,env_parallel.bash,env_parallel.zsh}

# The conda-forge binary supports SP4's glibc. Upstream CLI assets need 2.39.
unzip -p /tools/tree-sitter.conda 'pkg-*.tar.zst' | tar --zstd -x --strip-components=1 bin/tree-sitter
tree-sitter --version
git lfs install --system

ln -sf /usr/lib64/qt5/bin/qmake qmake
ln -sf /usr/lib64/qt5/bin/qml qml
qmake -v
