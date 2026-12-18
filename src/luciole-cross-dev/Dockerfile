# syntax=docker/dockerfile:1.7@sha256:a57df69d0ea827fb7266491f2813635de6f17269be881f696fbfdf2d83dda33e

ARG BASE_IMAGE=ubuntu:20.04
ARG IMAGE_FLAVOR=cpu

FROM scratch AS sources
ADD --checksum=sha256:e1fdeb5359407c948569905b4eb76af50b8bdb38b2bd3f2ad6516fe4a7186d6a \
    https://api.nuget.org/v3-flatcontainer/microsoft.ml.onnxruntime/1.18.1/microsoft.ml.onnxruntime.1.18.1.nupkg /onnxruntime.nupkg

FROM scratch AS opencv-sources
ADD --checksum=sha256:ddf76f9dffd322c7c3cb1f721d0887f62d747b82059342213138dc190f28bc6c \
    https://codeload.github.com/opencv/opencv/tar.gz/refs/tags/4.9.0 /opencv-4.9.0.tar.gz
ADD --checksum=sha256:8952c45a73b75676c522dd574229f563e43c271ae1d5bbbd26f8e2b6bc1a4dae \
    https://codeload.github.com/opencv/opencv_contrib/tar.gz/refs/tags/4.9.0 /opencv-contrib-4.9.0.tar.gz

FROM scratch AS gtest-sources
ADD --checksum=sha256:9dc9157a9a1551ec7a7e43daea9a694a0bb5fb8bec81235d8a1e6ef64c716dcb \
    https://codeload.github.com/google/googletest/tar.gz/refs/tags/release-1.10.0 /googletest.tar.gz

FROM ubuntu:18.04@sha256:152dc042452c496007f07ca9127571cb9c29697f42acbfad72324b2bb2e43c98 AS bionic-base

FROM bionic-base AS bionic-packages
RUN apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
        ca-certificates binutils-aarch64-linux-gnu gcc-8-aarch64-linux-gnu g++-8-aarch64-linux-gnu
COPY --chmod=0755 src/luciole-cross-dev/assemble-bionic-sdk.sh /tmp/assemble-bionic-sdk.sh
RUN /tmp/assemble-bionic-sdk.sh 8 /opt/cross/toolchains/aarch64-linux-gnu-gcc8 \
    /opt/cross/sysroots/ubuntu18.04-aarch64
COPY --chmod=0755 src/luciole-cross-dev/bionic-tool.sh /opt/cross/toolchains/aarch64-linux-gnu-gcc8/bin/aarch64-linux-gnu-gcc
COPY src/luciole-cross-dev/bionic-aarch64.cmake /opt/cross/targets/bionic-aarch64.cmake
COPY src/luciole-cross-dev/ubuntu18.04-aarch64-gcc8.cmake /opt/cross/targets/ubuntu18.04-aarch64-gcc8.cmake

FROM bionic-base AS bionic-gcc7-packages
RUN apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
        binutils-aarch64-linux-gnu gcc-7-aarch64-linux-gnu=7.5.0-3ubuntu1~18.04cross1 \
        g++-7-aarch64-linux-gnu=7.5.0-3ubuntu1~18.04cross1
COPY --chmod=0755 src/luciole-cross-dev/assemble-bionic-sdk.sh /tmp/assemble-bionic-sdk.sh
RUN /tmp/assemble-bionic-sdk.sh 7 /opt/cross/toolchains/aarch64-linux-gnu-gcc7
COPY --chmod=0755 src/luciole-cross-dev/bionic-tool.sh /opt/cross/toolchains/aarch64-linux-gnu-gcc7/bin/aarch64-linux-gnu-gcc
COPY src/luciole-cross-dev/ubuntu18.04-aarch64-gcc7.cmake /opt/cross/targets/ubuntu18.04-aarch64-gcc7.cmake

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
COPY src/luciole-cross-dev/aarch64-linux-gnu.cmake /opt/toolchains/aarch64-linux-gnu.cmake

FROM cross-tools AS sdk-tools
RUN apt-get update && apt-get install -y --no-install-recommends cmake ninja-build \
    && rm -rf /var/lib/apt/lists/*

FROM sdk-tools AS opencv-arm64
COPY --chmod=0755 src/luciole-cross-dev/build-opencv-arm64.sh /tmp/build-opencv-arm64.sh
RUN --network=none --mount=type=bind,from=opencv-sources,source=/opencv-4.9.0.tar.gz,target=/tmp/opencv-4.9.0.tar.gz \
    /tmp/build-opencv-arm64.sh

FROM sdk-tools AS gtest-arm64
COPY --chmod=0755 src/luciole-cross-dev/build-gtest-arm64.sh /tmp/build-gtest-arm64.sh
RUN --network=none --mount=type=bind,from=gtest-sources,source=/googletest.tar.gz,target=/tmp/googletest.tar.gz \
    /tmp/build-gtest-arm64.sh

FROM sdk-tools AS bionic-sdk
COPY --from=bionic-packages /opt/cross/ /opt/cross/
COPY --chmod=0755 src/luciole-cross-dev/build-opencv-arm64.sh /tmp/build-opencv-arm64.sh
RUN --network=none --mount=type=bind,from=opencv-sources,source=/opencv-4.9.0.tar.gz,target=/tmp/opencv-4.9.0.tar.gz \
    DESTDIR=/opt/cross/sysroots/ubuntu18.04-aarch64 /tmp/build-opencv-arm64.sh \
        /opt/cross/targets/ubuntu18.04-aarch64-gcc8.cmake /opt/third_party/opencv
COPY --chmod=0755 src/luciole-cross-dev/build-gtest-arm64.sh /tmp/build-gtest-arm64.sh
RUN --network=none --mount=type=bind,from=gtest-sources,source=/googletest.tar.gz,target=/tmp/googletest.tar.gz \
    DESTDIR=/opt/cross/sysroots/ubuntu18.04-aarch64 /tmp/build-gtest-arm64.sh \
        /opt/cross/targets/ubuntu18.04-aarch64-gcc8.cmake /opt/third_party/googletest
COPY --from=bionic-gcc7-packages /opt/cross/ /opt/cross/

FROM scratch AS jammy-packages
ADD --checksum=sha256:50cdef6c5baddaa00f60502cc8b59cc11065306ae575ad2f51e412a9b2a90364 \
    https://developer.arm.com/-/media/Files/downloads/gnu/11.3.rel1/binrel/arm-gnu-toolchain-11.3.rel1-x86_64-aarch64-none-linux-gnu.tar.xz /ubuntu22.04-aarch64.tar.xz
ADD --checksum=sha256:b1206b51690a810efc701e1d311e0ac5fd9a9f0f8e216585362512d805d261af \
    https://ports.ubuntu.com/ubuntu-ports/pool/main/g/glibc/libc6_2.35-0ubuntu3_arm64.deb /
ADD --checksum=sha256:2f254d6e843e413d549f407362885171c285f08383bb7e9392da855810ff78fd \
    https://ports.ubuntu.com/ubuntu-ports/pool/main/g/glibc/libc6-dev_2.35-0ubuntu3_arm64.deb /
ADD --checksum=sha256:b6e9a39b0ef3302053734e3a5e52ef12151566bb42d625feab7a502b3071c13b \
    https://ports.ubuntu.com/ubuntu-ports/pool/main/g/gcc-12/libgcc-s1_12-20220319-1ubuntu1_arm64.deb /
ADD --checksum=sha256:4ee878910f92c6ecf70ad61cb4377502713dbb2315bba855d18c5ea751f9ec77 \
    https://ports.ubuntu.com/ubuntu-ports/pool/main/g/gcc-11/libstdc++-11-dev_11.2.0-19ubuntu1_arm64.deb /
ADD --checksum=sha256:d9903f1cf4e3c0a74e0bd2f7c65e673c104833cfaaab370d3f2114ffd06728f3 \
    https://ports.ubuntu.com/ubuntu-ports/pool/main/g/gcc-12/libstdc++6_12-20220319-1ubuntu1_arm64.deb /
ADD --checksum=sha256:ffbdfcd181d87b92c108cb49ca20e152c0688825b5a1aac9ecbc63391b348aeb \
    https://ports.ubuntu.com/ubuntu-ports/pool/main/l/linux/linux-libc-dev_5.15.0-25.25_arm64.deb /

FROM scratch AS euler-packages
ADD --checksum=sha256:1e33d53dea59c8de823bbdfe0798280bdcd138636c7060da9d77a97ded095a84 \
    https://developer.arm.com/-/media/Files/downloads/gnu-a/10.3-2021.07/binrel/gcc-arm-10.3-2021.07-x86_64-aarch64-none-linux-gnu.tar.xz /openeuler22.03-aarch64.tar.xz
ADD --checksum=sha256:b8d70d582b2a80602aa2c9f7d7aae93a7b8ae49449711fad8c58c3c96febd80b \
    https://repo.openeuler.org/openEuler-22.03-LTS-SP4/OS/aarch64/Packages/glibc-2.34-152.oe2203sp4.aarch64.rpm /
ADD --checksum=sha256:e73d625be2564361be77f52950f2855ac9ad99d022b91bda1293ede396739468 \
    https://repo.openeuler.org/openEuler-22.03-LTS-SP4/OS/aarch64/Packages/glibc-devel-2.34-152.oe2203sp4.aarch64.rpm /
ADD --checksum=sha256:f763e6af5e7bb2cdc740540a6f5140948289710480de4e89899c623e0f1f5206 \
    https://repo.openeuler.org/openEuler-22.03-LTS-SP4/OS/aarch64/Packages/kernel-headers-5.10.0-216.0.0.115.oe2203sp4.aarch64.rpm /
ADD --checksum=sha256:d29c6d4eaa59cb0df6dc7eb036de1b9206e49e5898dffc9206edacaa5891b83d \
    https://repo.openeuler.org/openEuler-22.03-LTS-SP4/OS/aarch64/Packages/libgcc-10.3.1-62.oe2203sp4.aarch64.rpm /
ADD --checksum=sha256:8d1cee417cde7fefc8adc65916254e5d8908fe1570b81c188b98a9cfd01aafd0 \
    https://repo.openeuler.org/openEuler-22.03-LTS-SP4/OS/aarch64/Packages/libstdc%2B%2B-10.3.1-62.oe2203sp4.aarch64.rpm /
ADD --checksum=sha256:5a572907786fb62cdb67cdb692f3c16615cafabdfe92d1675213133b71088972 \
    https://repo.openeuler.org/openEuler-22.03-LTS-SP4/OS/aarch64/Packages/libstdc%2B%2B-devel-10.3.1-62.oe2203sp4.aarch64.rpm /

FROM sdk-tools AS arm-sdk-tools
RUN apt-get update && apt-get install -y --no-install-recommends libarchive-tools xz-utils \
    && rm -rf /var/lib/apt/lists/*
COPY --chmod=0755 src/luciole-cross-dev/assemble-arm-sdk.sh /tmp/assemble-arm-sdk.sh
COPY src/luciole-cross-dev/arm-gnu.cmake /opt/cross/targets/arm-gnu.cmake
COPY --chmod=0755 src/luciole-cross-dev/build-opencv-arm64.sh /tmp/build-opencv-arm64.sh
COPY --chmod=0755 src/luciole-cross-dev/build-gtest-arm64.sh /tmp/build-gtest-arm64.sh

FROM arm-sdk-tools AS jammy-sdk
RUN --network=none --mount=type=bind,from=jammy-packages,target=/packages \
    /tmp/assemble-arm-sdk.sh ubuntu22.04-aarch64 aarch64-linux-gnu-gcc11
COPY src/luciole-cross-dev/ubuntu22.04-aarch64-gcc11.cmake /opt/cross/targets/ubuntu22.04-aarch64-gcc11.cmake
RUN --network=none --mount=type=bind,from=opencv-sources,source=/opencv-4.9.0.tar.gz,target=/tmp/opencv-4.9.0.tar.gz \
    DESTDIR=/opt/cross/sysroots/ubuntu22.04-aarch64 /tmp/build-opencv-arm64.sh \
        /opt/cross/targets/ubuntu22.04-aarch64-gcc11.cmake /opt/third_party/opencv
RUN --network=none --mount=type=bind,from=gtest-sources,source=/googletest.tar.gz,target=/tmp/googletest.tar.gz \
    DESTDIR=/opt/cross/sysroots/ubuntu22.04-aarch64 /tmp/build-gtest-arm64.sh \
        /opt/cross/targets/ubuntu22.04-aarch64-gcc11.cmake /opt/third_party/googletest

FROM arm-sdk-tools AS euler-sdk
RUN --network=none --mount=type=bind,from=euler-packages,target=/packages \
    /tmp/assemble-arm-sdk.sh openeuler22.03-aarch64 aarch64-linux-gnu-openeuler-gcc10
COPY src/luciole-cross-dev/openeuler22.03-aarch64-gcc10.cmake /opt/cross/targets/openeuler22.03-aarch64-gcc10.cmake
RUN --network=none --mount=type=bind,from=opencv-sources,source=/opencv-4.9.0.tar.gz,target=/tmp/opencv-4.9.0.tar.gz \
    DESTDIR=/opt/cross/sysroots/openeuler22.03-aarch64 /tmp/build-opencv-arm64.sh \
        /opt/cross/targets/openeuler22.03-aarch64-gcc10.cmake /opt/third_party/opencv
RUN --network=none --mount=type=bind,from=gtest-sources,source=/googletest.tar.gz,target=/tmp/googletest.tar.gz \
    DESTDIR=/opt/cross/sysroots/openeuler22.03-aarch64 /tmp/build-gtest-arm64.sh \
        /opt/cross/targets/openeuler22.03-aarch64-gcc10.cmake /opt/third_party/googletest

FROM cross-tools AS cpu-tools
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
COPY src/luciole-cross-dev/requirements.txt /tmp/requirements.txt
RUN apt-get update && apt-get install -y --no-install-recommends python3-pip \
    && rm -rf /var/lib/apt/lists/* \
    && /usr/bin/python3 -m pip install --no-cache-dir uv==0.10.8 \
    && export UV_PYTHON_INSTALL_DIR=/opt/uv/python UV_NO_CACHE=1 \
    && uv python install 3.11 \
    && uv venv --python 3.11 --seed /opt/dev \
    && uv pip install --python /opt/dev/bin/python --requirement /tmp/requirements.txt
ENV PATH="/opt/dev/bin:${PATH}"

COPY --chmod=0755 src/luciole-cross-dev/install-onnxruntime-sdk.sh /tmp/scripts/install-onnxruntime-sdk.sh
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
RUN apt-get update && apt-get install -y --no-install-recommends \
        cmake libboost-all-dev libconsole-bridge-dev \
        libavcodec-dev libavformat-dev libavutil-dev libswscale-dev \
        libceres-dev libeigen3-dev libfreetype6-dev libharfbuzz-dev libhdf5-dev \
        libgstreamer1.0-dev libgstreamer-plugins-base1.0-dev libtesseract-dev \
        libogre-1.12-dev libqt5opengl5-dev libv4l-dev libvtk7-dev pkg-config qtbase5-dev \
    && rm -rf /var/lib/apt/lists/*

FROM cpu-tools AS opencv-amd64
COPY --chmod=0755 src/luciole-cross-dev/build-opencv-amd64.sh /tmp/build-opencv-amd64.sh
RUN --mount=type=cache,target=/var/cache/opencv-downloads,sharing=locked \
    --mount=type=bind,from=opencv-sources,source=/opencv-4.9.0.tar.gz,target=/tmp/opencv-4.9.0.tar.gz \
    --mount=type=bind,from=opencv-sources,source=/opencv-contrib-4.9.0.tar.gz,target=/tmp/opencv-contrib-4.9.0.tar.gz \
    /tmp/build-opencv-amd64.sh

FROM cpu-tools AS cpu
COPY --from=opencv-amd64 /opt/opencv/4.9 /opt/opencv/4.9
COPY --from=gtest-arm64 /opt/gtest/aarch64 /opt/gtest/aarch64
COPY --from=bionic-sdk /opt/cross/ /opt/cross/
COPY --from=jammy-sdk /opt/cross/ /opt/cross/
COPY --from=euler-sdk /opt/cross/ /opt/cross/
COPY src/luciole-cross-dev/ubuntu20.04-aarch64-gcc9.cmake /opt/cross/targets/ubuntu20.04-aarch64-gcc9.cmake
COPY --chmod=0755 src/luciole-cross-dev/link-ubuntu-sdk.sh /tmp/link-ubuntu-sdk.sh
RUN /tmp/link-ubuntu-sdk.sh && rm /tmp/link-ubuntu-sdk.sh
COPY --chmod=0755 vendor/image-kit/scripts/system/finalize-mirror.sh /tmp/scripts/finalize-mirror.sh
# Register the native SDK under CMake and pkg-config's standard /usr/local search paths.
RUN printf '%s\n' 'export PATH="/opt/dev/bin:$PATH"' > /etc/profile.d/luciole-development.sh \
    && printf '\n%s\n' '. /etc/profile.d/luciole-development.sh' >> /etc/zsh/zshenv \
    && printf '%s\n' /opt/opencv/4.9/lib > /etc/ld.so.conf.d/opencv-4.9.conf \
    && install -d -o root -g root -m 0755 /usr/local/lib/pkgconfig \
    && ln -s /opt/opencv/4.9 /usr/local/opencv-4.9 \
    && ln -s /opt/opencv/4.9/lib/pkgconfig/opencv4.pc /usr/local/lib/pkgconfig/opencv4.pc \
    && chmod 1777 /tmp \
    && /tmp/scripts/finalize-mirror.sh --mirror aliyun \
    && rm -rf /tmp/scripts /tmp/assets /tmp/*requirements.txt \
    && ldconfig

COPY --chmod=0755 vendor/image-kit/assets/docker-entrypoint.sh /usr/local/bin/docker-entrypoint
ENV SSH_USER=${USERNAME} SSH_MODE=key-only XDG_RUNTIME_DIR=/run/user/${USER_UID}
USER ${USERNAME}
ENTRYPOINT ["/usr/local/bin/docker-entrypoint"]
CMD ["/bin/zsh"]

FROM scratch AS cann-packages
ADD --checksum=sha256:2cd6412133f1388761051f94f7f59ce428ba2836335ac37dbfd1b96dc6eca5b9 \
    https://ascend-repo.obs.cn-east-2.myhuaweicloud.com/CANN/CANN%208.5.0/Ascend-cann-toolkit_8.5.0_linux-x86_64.run /cann-toolkit.run
ADD --checksum=sha256:ad6f10e0d899059ab78fae7c6b6877926e025ab5d78369126ebe4bb4e98591b8 \
    https://ascend-repo.obs.cn-east-2.myhuaweicloud.com/CANN/CANN%208.5.0/Ascend-cann-310b-ops_8.5.0_linux-x86_64.run /cann-310b-ops.run

FROM ${BASE_IMAGE} AS cann
USER root

# Use the upstream archive during builds and keep the inherited user mirrors.
RUN sed 's@mirrors.aliyun.com/ubuntu@azure.archive.ubuntu.com/ubuntu@g' \
        /etc/apt/sources.list > /tmp/cann-apt.list \
    && apt-get -o Dir::Etc::sourcelist=/tmp/cann-apt.list -o Dir::Etc::sourceparts=- update \
    && apt-get -o Dir::Etc::sourcelist=/tmp/cann-apt.list -o Dir::Etc::sourceparts=- \
        install -y --no-install-recommends libnuma1 libxml2 \
    && rm -rf /var/lib/apt/lists/* /tmp/cann-apt.list

COPY src/luciole-cross-dev/atc-requirements.txt /tmp/atc-requirements.txt
RUN export UV_PYTHON_INSTALL_DIR=/opt/uv/python UV_PYTHON_DOWNLOADS=never UV_NO_CACHE=1 \
    && uv venv --managed-python --python 3.11 --seed /opt/cann-python \
    && uv pip install --python /opt/cann-python/bin/python --requirement /tmp/atc-requirements.txt \
    && rm /tmp/atc-requirements.txt

COPY --chmod=0755 src/luciole-cross-dev/install-cann.sh /tmp/install-cann.sh
RUN --network=none --mount=type=bind,from=cann-packages,source=/cann-toolkit.run,target=/tmp/cann-toolkit.run \
    --mount=type=bind,from=cann-packages,source=/cann-310b-ops.run,target=/tmp/cann-310b-ops.run \
    /tmp/install-cann.sh && rm /tmp/install-cann.sh
# Share only the target headers and linker stub across the four sysroots.
RUN for root in /opt/cross/sysroots/*-aarch64; do \
        mkdir -p "$root/usr/local/Ascend/cann/devlib/aarch64" && \
        ln -s /usr/local/Ascend/cann/include "$root/usr/local/Ascend/cann/include" && \
        ln -s /usr/local/Ascend/cann/devlib/aarch64/libascendcl.so "$root/usr/local/Ascend/cann/devlib/aarch64/" || exit 1; \
    done
COPY --chmod=0755 src/luciole-cross-dev/atc.sh /usr/local/bin/atc

ARG USERNAME=luciole
USER ${USERNAME}

# Select the final stage for this manifest variant.
FROM ${IMAGE_FLAVOR} AS image
