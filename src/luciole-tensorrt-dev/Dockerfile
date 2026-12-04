# syntax=docker/dockerfile:1.7@sha256:a57df69d0ea827fb7266491f2813635de6f17269be881f696fbfdf2d83dda33e

ARG BASE_IMAGE=nvidia/cuda:12.9.2-cudnn-devel-ubuntu20.04

FROM scratch AS onnxruntime-package
ADD --checksum=sha256:e1fdeb5359407c948569905b4eb76af50b8bdb38b2bd3f2ad6516fe4a7186d6a \
    https://api.nuget.org/v3-flatcontainer/microsoft.ml.onnxruntime/1.18.1/microsoft.ml.onnxruntime.1.18.1.nupkg /onnxruntime.nupkg

FROM ${BASE_IMAGE} AS development

ENV DEBIAN_FRONTEND=noninteractive \
    LANG=en_US.UTF-8 LANGUAGE=en_US:en \
    EDITOR=vim VISUAL=vim QT_X11_NO_MITSHM=1

ARG TZ=Asia/Shanghai
COPY --chmod=0755 vendor/image-kit/scripts/system/system.sh /tmp/scripts/system.sh
RUN sed -i -E \
        's@https?://(archive|security)\.ubuntu\.com/@https://azure.archive.ubuntu.com/@g' \
        /etc/apt/sources.list \
    && printf '%s\n' 'Acquire::Retries "3";' 'Acquire::https::Timeout "30";' \
        > /etc/apt/apt.conf.d/80-luciole-download-retries \
    && /tmp/scripts/system.sh --timezone "${TZ}" --upgrade false

COPY --chmod=0755 vendor/image-kit/scripts/dev/dev-tools.sh /tmp/scripts/dev-tools.sh
RUN /tmp/scripts/dev-tools.sh
COPY --chmod=0755 src/_scripts/dev/luciole-dev-tools.sh /tmp/scripts/luciole-dev-tools.sh
RUN /tmp/scripts/luciole-dev-tools.sh
COPY --chmod=0755 vendor/image-kit/scripts/integrations/wslg.sh /tmp/scripts/wslg.sh
RUN /tmp/scripts/wslg.sh

ARG TENSORRT_VERSION=10.13.0.35-1+cuda12.9
RUN apt-get update && apt-get install -y --no-install-recommends \
        binutils-aarch64-linux-gnu gcc-aarch64-linux-gnu g++-aarch64-linux-gnu \
        libc6-dev-arm64-cross libnuma1 libxml2 python3-pip \
        "libnvinfer-bin=${TENSORRT_VERSION}" "libnvinfer-dev=${TENSORRT_VERSION}" \
        "libnvinfer-plugin-dev=${TENSORRT_VERSION}" "libnvonnxparsers-dev=${TENSORRT_VERSION}" \
    && rm -rf /var/lib/apt/lists/* \
    && ln -s /usr/src/tensorrt/bin/trtexec /usr/local/bin/trtexec

COPY --chmod=0755 vendor/image-kit/scripts/dev/cmake.sh /tmp/scripts/cmake.sh
RUN /tmp/scripts/cmake.sh --version 4.3.2 \
    --sha256 791ae3604841ca03cb3889a3ad89165346e4b180ae3448efd4b0caa9ef46d245
COPY src/luciole-tensorrt-dev/aarch64-linux-gnu.cmake /opt/toolchains/aarch64-linux-gnu.cmake

ARG LIBDATACHANNEL_VERSION=v0.24.5
COPY --chmod=0755 vendor/image-kit/scripts/libraries/libdatachannel.sh /tmp/scripts/libdatachannel.sh
RUN /tmp/scripts/libdatachannel.sh --version "${LIBDATACHANNEL_VERSION}"
ARG RPCLIB_VERSION=v2.3.0
COPY --chmod=0755 vendor/image-kit/scripts/libraries/rpclib.sh /tmp/scripts/rpclib.sh
RUN /tmp/scripts/rpclib.sh --version "${RPCLIB_VERSION}"
ARG ICEORYX_VERSION=v2.0.8
COPY --chmod=0755 vendor/image-kit/scripts/libraries/iceoryx.sh /tmp/scripts/iceoryx.sh
RUN /tmp/scripts/iceoryx.sh --version "${ICEORYX_VERSION}"
COPY --chmod=0755 vendor/image-kit/scripts/dev/clang.sh /tmp/scripts/clang.sh
RUN /tmp/scripts/clang.sh

COPY --chmod=0755 vendor/image-kit/scripts/dev/micromamba.sh /tmp/scripts/micromamba.sh
RUN /tmp/scripts/micromamba.sh --version 2.10.0-0 \
    --sha256-amd64 701f39c06f8e6a670a0e186c8479b9e5c0502a2f0cda6cef65d83bdd2875e8bd

# Keep CANN's Python dependencies isolated from the ONNX Runtime environment.
# uv reserves the sibling toolchains directory for legacy managed Python migration.
COPY vendor/image-kit/assets/python-dev-requirements.txt /tmp/python-dev-requirements.txt
COPY src/luciole-tensorrt-dev/requirements.txt /tmp/requirements.txt
COPY src/luciole-tensorrt-dev/atc-requirements.txt /tmp/atc-requirements.txt
RUN /usr/bin/python3 -m pip install --no-cache-dir uv==0.10.8 \
    && export UV_PYTHON_INSTALL_DIR=/opt/uv/python UV_NO_CACHE=1 \
    && uv python install 3.11 \
    && uv venv --python 3.11 --seed /opt/dev \
    && uv venv --python 3.11 --seed /opt/cann-python \
    && uv pip install --python /opt/dev/bin/python --requirement /tmp/requirements.txt \
    && uv pip install --python /opt/cann-python/bin/python --requirement /tmp/atc-requirements.txt
ENV PATH="/opt/dev/bin:${PATH}"

RUN --mount=type=bind,from=onnxruntime-package,source=/onnxruntime.nupkg,target=/tmp/onnxruntime.nupkg <<'BASH'
#!/bin/bash
set -euo pipefail
temp_dir=$(mktemp -d)
trap 'rm -rf -- "$temp_dir"' EXIT
unzip -q /tmp/onnxruntime.nupkg 'build/native/include/*.h' LICENSE ThirdPartyNotices.txt \
    'runtimes/linux-x64/native/libonnxruntime.so' \
    'runtimes/linux-arm64/native/libonnxruntime.so' -d "$temp_dir"
for arch in x86_64 aarch64; do
    install -d "/opt/onnxruntime/$arch/lib"
    cp -a "$temp_dir/build/native/include" "/opt/onnxruntime/$arch/include"
done
install -m 0644 "$temp_dir/LICENSE" "$temp_dir/ThirdPartyNotices.txt" /opt/onnxruntime
install -m 0755 "$temp_dir/runtimes/linux-x64/native/libonnxruntime.so" \
    /opt/onnxruntime/x86_64/lib/libonnxruntime.so.1.18.1
install -m 0755 "$temp_dir/runtimes/linux-arm64/native/libonnxruntime.so" \
    /opt/onnxruntime/aarch64/lib/libonnxruntime.so.1.18.1
for arch in x86_64 aarch64; do
    ln -s libonnxruntime.so.1.18.1 "/opt/onnxruntime/$arch/lib/libonnxruntime.so"
done
printf '%s\n' /opt/onnxruntime/x86_64/lib > /etc/ld.so.conf.d/onnxruntime.conf
BASH

ARG USERNAME=luciole
ARG USER_UID=1000
ARG USER_GID=${USER_UID}
COPY --chmod=0755 vendor/image-kit/scripts/system/user.sh /tmp/scripts/user.sh
RUN /tmp/scripts/user.sh --username "${USERNAME}" --uid "${USER_UID}" --gid "${USER_GID}"
COPY --chmod=0755 vendor/image-kit/scripts/system/ssh.sh /tmp/scripts/ssh.sh
RUN /tmp/scripts/ssh.sh --user "${USERNAME}" --mode key-only

USER ${USERNAME}
WORKDIR /home/${USERNAME}
ENV HOME=/home/${USERNAME}
COPY --chmod=0755 vendor/image-kit/scripts/dev/devshell.sh /tmp/scripts/devshell.sh
# Focal uses glibc 2.31. Select upstream builds that support older Linux userspace.
RUN sudo -n sed -i \
        -e 's@github.com/neovim/neovim/releases/@github.com/neovim/neovim-releases/releases/@' \
        -e '/EZA_ARCH=/s@x86_64-unknown-linux-gnu@x86_64-unknown-linux-musl@' /tmp/scripts/devshell.sh \
    && /tmp/scripts/devshell.sh --enabled true
COPY vendor/image-kit/assets/.pre-commit-config.yaml /tmp/assets/.pre-commit-config.yaml
COPY --chmod=0755 vendor/image-kit/scripts/dev/precommit.sh /tmp/scripts/precommit.sh
RUN /tmp/scripts/precommit.sh --config /tmp/assets/.pre-commit-config.yaml

FROM scratch AS cann-packages
ADD --checksum=sha256:2cd6412133f1388761051f94f7f59ce428ba2836335ac37dbfd1b96dc6eca5b9 \
    https://ascend-repo.obs.cn-east-2.myhuaweicloud.com/CANN/CANN%208.5.0/Ascend-cann-toolkit_8.5.0_linux-x86_64.run /cann-toolkit.run
ADD --checksum=sha256:ad6f10e0d899059ab78fae7c6b6877926e025ab5d78369126ebe4bb4e98591b8 \
    https://ascend-repo.obs.cn-east-2.myhuaweicloud.com/CANN/CANN%208.5.0/Ascend-cann-310b-ops_8.5.0_linux-x86_64.run /cann-310b-ops.run

FROM development
USER root
RUN --network=none --mount=type=bind,from=cann-packages,source=/cann-toolkit.run,target=/tmp/cann-toolkit.run \
    --mount=type=bind,from=cann-packages,source=/cann-310b-ops.run,target=/tmp/cann-310b-ops.run <<'BASH'
#!/bin/bash
set -eo pipefail
# Preserve the installer status if reading a diagnostic log fails.
trap 'status=$?; for log in /var/log/ascend_seclog/*.log; do
    if [ -f "$log" ]; then printf "\n%s\n" "$log"; tail -n 35 -- "$log" || :; fi
done; exit "$status"' ERR

export HOME=/root PATH="/opt/cann-python/bin:$PATH"
cd /root
umask 022
chmod 1777 /tmp
# Neovim's rsync preserves the dev user's ownership of the extracted directory.
install -d -o root -g root -m 0755 /usr/local /usr/local/Ascend
bash /tmp/cann-toolkit.run --quiet --install --install-for-all --install-path=/usr/local/Ascend
source /usr/local/Ascend/cann/set_env.sh
bash /tmp/cann-310b-ops.run --quiet --install --install-for-all --install-path=/usr/local/Ascend
test -r /usr/local/Ascend/cann/include/acl/acl.h
test -r /usr/local/Ascend/cann/devlib/aarch64/libascendcl.so
BASH
COPY --chmod=0755 src/luciole-tensorrt-dev/atc.sh /usr/local/bin/atc

COPY --chmod=0755 vendor/image-kit/scripts/system/finalize-mirror.sh /tmp/scripts/finalize-mirror.sh
RUN printf '%s\n' 'export PATH="/opt/dev/bin:/usr/local/cuda/bin:$PATH"' \
        > /etc/profile.d/luciole-development.sh \
    && printf '\n%s\n' '. /etc/profile.d/luciole-development.sh' >> /etc/zsh/zshenv \
    && /tmp/scripts/finalize-mirror.sh --mirror aliyun \
    && rm -rf /tmp/scripts /tmp/assets /tmp/*requirements.txt \
    && ldconfig

COPY --chmod=0755 vendor/image-kit/assets/docker-entrypoint.sh /usr/local/bin/docker-entrypoint
ENV SSH_USER=${USERNAME} SSH_MODE=key-only XDG_RUNTIME_DIR=/run/user/${USER_UID}
USER ${USERNAME}
ENTRYPOINT ["/usr/local/bin/docker-entrypoint"]
CMD ["/bin/zsh"]
