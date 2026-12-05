# syntax=docker/dockerfile:1.7@sha256:a57df69d0ea827fb7266491f2813635de6f17269be881f696fbfdf2d83dda33e

ARG BASE_IMAGE=ubuntu:20.04

FROM scratch AS sources
ADD --checksum=sha256:e1fdeb5359407c948569905b4eb76af50b8bdb38b2bd3f2ad6516fe4a7186d6a \
    https://api.nuget.org/v3-flatcontainer/microsoft.ml.onnxruntime/1.18.1/microsoft.ml.onnxruntime.1.18.1.nupkg /onnxruntime.nupkg
ADD --checksum=sha256:9ccb2192d7e8c03c58fee07051364d94ed7599363f3b0dce1c5e6cc11c1bb0ec \
    https://codeload.github.com/opencv/opencv/tar.gz/refs/tags/4.2.0 /opencv.tar.gz

FROM ${BASE_IMAGE} AS system
ENV DEBIAN_FRONTEND=noninteractive \
    LANG=en_US.UTF-8 LANGUAGE=en_US:en \
    EDITOR=vim VISUAL=vim QT_X11_NO_MITSHM=1

ARG TZ=Asia/Shanghai
COPY --chmod=0755 vendor/image-kit/scripts/system/system.sh /tmp/scripts/system.sh
RUN sed -i -E \
        's@http://(archive|security)\.ubuntu\.com/@http://azure.archive.ubuntu.com/@g' \
        /etc/apt/sources.list \
    && printf '%s\n' 'Acquire::Retries "3";' 'Acquire::https::Timeout "30";' \
        > /etc/apt/apt.conf.d/80-luciole-download-retries \
    && apt-get update && apt-get install -y --no-install-recommends ca-certificates \
    && sed -i 's@http://azure.archive.ubuntu.com/@https://azure.archive.ubuntu.com/@g' \
        /etc/apt/sources.list \
    && /tmp/scripts/system.sh --timezone "${TZ}" --upgrade false

FROM system AS cross-tools
RUN apt-get update && apt-get install -y --no-install-recommends \
        binutils-aarch64-linux-gnu gcc-aarch64-linux-gnu g++-aarch64-linux-gnu \
        libc6-dev-arm64-cross \
    && rm -rf /var/lib/apt/lists/*
COPY src/luciole-cpu-dev/aarch64-linux-gnu.cmake /opt/toolchains/aarch64-linux-gnu.cmake

FROM cross-tools AS opencv-arm64
RUN apt-get update && apt-get install -y --no-install-recommends cmake ninja-build \
    && rm -rf /var/lib/apt/lists/*
COPY --chmod=0755 src/luciole-cpu-dev/build-opencv-arm64.sh /tmp/build-opencv-arm64.sh
RUN --network=none --mount=type=bind,from=sources,source=/opencv.tar.gz,target=/tmp/opencv.tar.gz \
    /tmp/build-opencv-arm64.sh

FROM cross-tools AS development
COPY --chmod=0755 vendor/image-kit/scripts/dev/dev-tools.sh /tmp/scripts/dev-tools.sh
RUN /tmp/scripts/dev-tools.sh
COPY --chmod=0755 src/_scripts/dev/luciole-dev-tools.sh /tmp/scripts/luciole-dev-tools.sh
RUN /tmp/scripts/luciole-dev-tools.sh
COPY --chmod=0755 vendor/image-kit/scripts/integrations/wslg.sh /tmp/scripts/wslg.sh
RUN /tmp/scripts/wslg.sh

COPY --chmod=0755 vendor/image-kit/scripts/dev/cmake.sh /tmp/scripts/cmake.sh
RUN /tmp/scripts/cmake.sh --version 4.3.2 \
    --sha256 791ae3604841ca03cb3889a3ad89165346e4b180ae3448efd4b0caa9ef46d245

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

# Keep the managed interpreter separate from the ARM64 compiler toolchain directory.
COPY vendor/image-kit/assets/python-dev-requirements.txt /tmp/python-dev-requirements.txt
COPY src/luciole-cpu-dev/requirements.txt /tmp/requirements.txt
RUN apt-get update && apt-get install -y --no-install-recommends python3-pip \
    && rm -rf /var/lib/apt/lists/* \
    && /usr/bin/python3 -m pip install --no-cache-dir uv==0.10.8 \
    && export UV_PYTHON_INSTALL_DIR=/opt/uv/python UV_NO_CACHE=1 \
    && uv python install 3.11 \
    && uv venv --python 3.11 --seed /opt/dev \
    && uv pip install --python /opt/dev/bin/python --requirement /tmp/requirements.txt
ENV PATH="/opt/dev/bin:${PATH}"

COPY --chmod=0755 src/luciole-cpu-dev/install-onnxruntime-sdk.sh /tmp/scripts/install-onnxruntime-sdk.sh
RUN --mount=type=bind,from=sources,source=/onnxruntime.nupkg,target=/tmp/onnxruntime.nupkg \
    /tmp/scripts/install-onnxruntime-sdk.sh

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
# Select upstream binaries compatible with Focal's glibc.
RUN sudo -n sed -i \
        -e 's@github.com/neovim/neovim/releases/@github.com/neovim/neovim-releases/releases/@' \
        -e '/EZA_ARCH=/s@x86_64-unknown-linux-gnu@x86_64-unknown-linux-musl@' /tmp/scripts/devshell.sh \
    && /tmp/scripts/devshell.sh --enabled true
COPY vendor/image-kit/assets/.pre-commit-config.yaml /tmp/assets/.pre-commit-config.yaml
COPY --chmod=0755 vendor/image-kit/scripts/dev/precommit.sh /tmp/scripts/precommit.sh
RUN /tmp/scripts/precommit.sh --config /tmp/assets/.pre-commit-config.yaml

USER root
COPY --from=opencv-arm64 /opt/opencv/aarch64 /opt/opencv/aarch64
COPY --chmod=0755 vendor/image-kit/scripts/system/finalize-mirror.sh /tmp/scripts/finalize-mirror.sh
RUN printf '%s\n' 'export PATH="/opt/dev/bin:$PATH"' > /etc/profile.d/luciole-development.sh \
    && printf '\n%s\n' '. /etc/profile.d/luciole-development.sh' >> /etc/zsh/zshenv \
    && install -d -o root -g root -m 0755 /usr/local \
    && chmod 1777 /tmp \
    && /tmp/scripts/finalize-mirror.sh --mirror aliyun \
    && rm -rf /tmp/scripts /tmp/assets /tmp/*requirements.txt \
    && ldconfig

COPY --chmod=0755 vendor/image-kit/assets/docker-entrypoint.sh /usr/local/bin/docker-entrypoint
ENV SSH_USER=${USERNAME} SSH_MODE=key-only XDG_RUNTIME_DIR=/run/user/${USER_UID}
USER ${USERNAME}
ENTRYPOINT ["/usr/local/bin/docker-entrypoint"]
CMD ["/bin/zsh"]
