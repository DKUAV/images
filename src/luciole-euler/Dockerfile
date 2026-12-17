# syntax=docker/dockerfile:1.7@sha256:a57df69d0ea827fb7266491f2813635de6f17269be881f696fbfdf2d83dda33e

ARG BASE_IMAGE=openeuler/openeuler:22.03@sha256:3a32205b66ee48eb18d323b16ccee61abb95be342e45125c8519b36200023d80
FROM ${BASE_IMAGE} AS system
ENV HOME=/root LANG=en_US.UTF-8 TZ=Asia/Shanghai EDITOR=vim VISUAL=vim

# Keep the release's signed SP4 repositories and their system Python.
ADD https://repo.openeuler.org/openEuler-22.03-LTS-SP4/OS/aarch64/RPM-GPG-KEY-openEuler /tmp/openEuler.key
COPY src/luciole-euler/packages.txt /tmp/packages.txt
RUN test "$(uname -m)" = aarch64 \
    && rpm --import /tmp/openEuler.key \
    && cp /etc/yum.repos.d/openEuler.repo /tmp/upstream.repo \
    && sed -i -e '/^metalink=/d' -e 's|^gpgkey=.*|gpgkey=file:///tmp/openEuler.key|' \
        -e 's|^baseurl=https://repo.openeuler.org/\(.*\)|baseurl=https://mirrors.ustc.edu.cn/openeuler/\1 https://mirrors.huaweicloud.com/openeuler/\1|' \
        /etc/yum.repos.d/openEuler.repo \
    && dnf -y --disablerepo=source,debuginfo,update-source --setopt=max_parallel_downloads=10 \
        --setopt=install_weak_deps=False install $(cat /tmp/packages.txt) \
    && dnf clean all && rm /tmp/packages.txt /tmp/openEuler.key \
    && sed 's|http://repo.openeuler.org|https://repo.openeuler.org|g' /tmp/upstream.repo > /etc/yum.repos.d/openEuler.repo \
    && rm /tmp/upstream.repo \
    && ln -snf "/usr/share/zoneinfo/$TZ" /etc/localtime

# Use the distribution's GCC 12 C++ ABI for WebEngine and downstream builds.
ENV PATH="/opt/openEuler/gcc-toolset-12/root/usr/bin:${PATH}" \
    LD_LIBRARY_PATH=/opt/openEuler/gcc-toolset-12/root/usr/lib64
RUN ln -s "$(command -v gcc)" /usr/local/bin/gcc-12 \
    && ln -s "$(command -v g++)" /usr/local/bin/g++-12 \
    && test "$(gcc-12 -dumpversion | cut -d. -f1)" = 12

FROM scratch AS python-source
ADD https://www.python.org/ftp/python/3.11.14/Python-3.11.14.tgz /python.tar.gz

FROM system AS python
# Leave the RPM-managed /usr/bin/python3 in place for DNF and ROS.
ENV PATH="/opt/python/bin:${PATH}" PIP_DISABLE_PIP_VERSION_CHECK=1
RUN --mount=type=bind,from=python-source,target=/sources \
    tar -xf /sources/python.tar.gz -C /tmp && cd /tmp/Python-3.11.14 \
    && ./configure --prefix=/opt/python --enable-shared --with-ensurepip=install \
    && make -j4 && make install \
    && echo /opt/python/lib > /etc/ld.so.conf.d/python311.conf && ldconfig \
    && ln -s python3 /opt/python/bin/python && ln -s pip3 /opt/python/bin/pip \
    && python -m pip install --no-cache-dir --upgrade pip \
    && cd / && rm -rf /tmp/Python-3.11.14

FROM python AS models
COPY vendor/image-kit/assets/python-dev-requirements.txt /tmp/python-dev-requirements.txt
COPY src/_assets/ascend-vision-requirements.txt /tmp/ascend-vision-requirements.txt
COPY src/_assets/onnx-requirements.txt /tmp/onnx-requirements.txt
COPY src/ascend-atc/vision-constraints.txt /tmp/vision-constraints.txt
COPY src/ascend-atc/requirements.txt /tmp/amct-requirements.txt
COPY src/luciole-euler/requirements.txt /tmp/requirements.txt
# ONNX Script needs a newer ONNX. Keep the remaining tools in the default Python.
RUN grep -vx onnxscript /tmp/onnx-requirements.txt > /tmp/onnx-default.txt \
    && MAX_JOBS=4 CMAKE_POLICY_VERSION_MINIMUM=3.5 python -m pip install --no-cache-dir \
        -c /tmp/vision-constraints.txt -r /tmp/python-dev-requirements.txt \
        -r /tmp/ascend-vision-requirements.txt -r /tmp/onnx-default.txt \
        -r /tmp/amct-requirements.txt -r /tmp/requirements.txt \
    && python -m venv /opt/onnxscript \
    && /opt/onnxscript/bin/python -m pip install --no-cache-dir onnxscript

ADD https://ascend-repo.obs.cn-east-2.myhuaweicloud.com/CANN/CANN%208.5.0/Ascend-cann-amct_8.5.0_linux-aarch64.tar.gz /tmp/amct.tar.gz

# Supply verified ORT headers so AMCT's setup does not download them itself.
ADD https://cdn.jsdelivr.net/gh/microsoft/onnxruntime@v1.16.0/include/onnxruntime/core/session/onnxruntime_cxx_api.h /tmp/amct_onnx_op/inc/onnxruntime_cxx_api.h
ADD https://cdn.jsdelivr.net/gh/microsoft/onnxruntime@v1.16.0/include/onnxruntime/core/session/onnxruntime_cxx_inline.h /tmp/amct_onnx_op/inc/onnxruntime_cxx_inline.h
ADD https://cdn.jsdelivr.net/gh/microsoft/onnxruntime@v1.16.0/include/onnxruntime/core/session/onnxruntime_c_api.h /tmp/amct_onnx_op/inc/onnxruntime_c_api.h
ADD https://cdn.jsdelivr.net/gh/microsoft/onnxruntime@v1.16.0/include/onnxruntime/core/session/onnxruntime_session_options_config_keys.h /tmp/amct_onnx_op/inc/onnxruntime_session_options_config_keys.h
ADD https://cdn.jsdelivr.net/gh/microsoft/onnxruntime@v1.16.0/include/onnxruntime/core/session/onnxruntime_float16.h /tmp/amct_onnx_op/inc/onnxruntime_float16.h

RUN --network=none tar -xzf /tmp/amct.tar.gz -C /tmp ./amct_acl ./amct_onnx \
    && python -m pip install --no-deps /tmp/amct_onnx/amct_onnx-0.23.2-py3-none-linux_aarch64.whl \
    && tar -xzf /tmp/amct_onnx/amct_onnx_op.tar.gz -C /tmp \
    && cd /tmp/amct_onnx_op \
    && python setup.py build \
    && python -m pip check \
    && python -c "import amct_onnx, cv2, onnx, onnxruntime, onnxsim, onnxslim, onnxoptimizer, onnx_graphsurgeon, onnxconverter_common" \
    && /opt/onnxscript/bin/python -c "import onnxscript"

FROM scratch AS opencv-sources
ADD https://codeload.github.com/opencv/opencv/tar.gz/refs/tags/4.9.0 /opencv-4.9.0.tar.gz
ADD https://codeload.github.com/opencv/opencv_contrib/tar.gz/refs/tags/4.9.0 /opencv-contrib-4.9.0.tar.gz

FROM system AS opencv
RUN --mount=type=bind,from=opencv-sources,target=/sources \
    tar -xf /sources/opencv-4.9.0.tar.gz -C /tmp \
    && tar -xf /sources/opencv-contrib-4.9.0.tar.gz -C /tmp \
    && cmake -S /tmp/opencv-4.9.0 -B /tmp/build -G Ninja \
        -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=/opt/opencv/4.9 \
        -DCMAKE_INSTALL_LIBDIR=lib -DOPENCV_GENERATE_PKGCONFIG=ON \
        -DOPENCV_EXTRA_MODULES_PATH=/tmp/opencv_contrib-4.9.0/modules \
        -DWITH_QT=5 -DWITH_OPENGL=ON -DWITH_FFMPEG=ON -DWITH_GSTREAMER=ON \
        -DWITH_IPP=OFF -DWITH_CUDA=OFF -DBUILD_TESTS=OFF -DBUILD_PERF_TESTS=OFF \
        -DBUILD_EXAMPLES=OFF -DBUILD_opencv_apps=OFF -DBUILD_JAVA=OFF \
        -DBUILD_opencv_python2=OFF -DBUILD_opencv_python3=OFF \
    && cmake --build /tmp/build --parallel 4 --target install \
    && rm -rf /tmp/build /tmp/opencv*

# SP4 has Qt 5.15.2 but lacks WebEngine on aarch64.
FROM scratch AS webengine-rpms
ADD https://archives.fedoraproject.org/pub/archive/fedora/linux/releases/34/Everything/aarch64/os/Packages/q/qt5-qtwebengine-5.15.2-9.fc34.aarch64.rpm /qt5-qtwebengine-5.15.2-9.rpm
ADD https://archives.fedoraproject.org/pub/archive/fedora/linux/releases/34/Everything/aarch64/os/Packages/q/qt5-qtwebengine-devel-5.15.2-9.fc34.aarch64.rpm /qt5-qtwebengine-devel-5.15.2-9.rpm
ADD https://archives.fedoraproject.org/pub/archive/fedora/linux/releases/34/Everything/aarch64/os/Packages/q/qt5-qtwebengine-devtools-5.15.2-9.fc34.aarch64.rpm /qt5-qtwebengine-devtools-5.15.2-9.rpm
ADD https://archives.fedoraproject.org/pub/archive/fedora/linux/releases/34/Everything/aarch64/os/Packages/l/libicu-67.1-6.fc34.aarch64.rpm /libicu-67.1-6.rpm
ADD https://archives.fedoraproject.org/pub/archive/fedora/linux/releases/34/Everything/aarch64/os/Packages/l/libvpx-1.9.0-3.fc34.aarch64.rpm /libvpx-1.9.0-3.rpm
ADD https://archives.fedoraproject.org/pub/archive/fedora/linux/releases/34/Everything/aarch64/os/Packages/r/re2-20190801-8.fc34.aarch64.rpm /re2-20190801-8.rpm

FROM system AS qt
COPY --chmod=0755 src/luciole-euler/install-webengine.sh /tmp/install-webengine.sh
RUN --mount=type=bind,from=webengine-rpms,target=/rpms /tmp/install-webengine.sh

FROM scratch AS library-sources
ADD https://codeload.github.com/zeux/pugixml/tar.gz/refs/tags/v1.15 /pugixml.tar.gz
ADD https://codeload.github.com/jtv/libpqxx/tar.gz/refs/tags/7.9.2 /libpqxx.tar.gz
ADD https://codeload.github.com/microsoft/cpprestsdk/tar.gz/refs/tags/v2.10.19 /cpprestsdk.tar.gz
ADD https://codeload.github.com/zaphoyd/websocketpp/tar.gz/refs/tags/0.8.2 /websocketpp.tar.gz
ADD https://gstreamer.freedesktop.org/src/gst-plugins-good/gst-plugins-good-1.18.4.tar.xz /gstgood.tar.xz
ADD https://gstreamer.freedesktop.org/src/gst-plugins-ugly/gst-plugins-ugly-1.18.4.tar.xz /gstugly.tar.xz
ADD https://download.gnome.org/sources/meld/3.22/meld-3.22.2.tar.xz /meld.tar.xz

FROM qt AS libraries
COPY --chmod=0755 src/luciole-euler/install-libraries.sh /tmp/install-libraries.sh
RUN --mount=type=bind,from=library-sources,target=/sources /tmp/install-libraries.sh

COPY --chmod=0755 vendor/image-kit/scripts/libraries/libdatachannel.sh /tmp/libdatachannel.sh
RUN /tmp/libdatachannel.sh --version v0.24.5
COPY --chmod=0755 vendor/image-kit/scripts/libraries/rpclib.sh /tmp/rpclib.sh
RUN /tmp/rpclib.sh --version v2.3.0
COPY --chmod=0755 vendor/image-kit/scripts/libraries/iceoryx.sh /tmp/iceoryx.sh
# ACL and ncurses development headers are already installed by DNF.
RUN sed -i -e '/^apt-get /d' -e 's/^sudo cmake /cmake /' /tmp/iceoryx.sh \
    && /tmp/iceoryx.sh --version v2.0.8 \
    && rm -rf /tmp/iceoryx

FROM scratch AS bridge-sources
ADD https://codeload.github.com/ros-perception/vision_opencv/tar.gz/refs/tags/1.16.2 /vision_opencv.tar.gz
ADD https://codeload.github.com/ros/rosconsole_bridge/tar.gz/refs/tags/0.5.5 /rosconsole_bridge.tar.gz

FROM libraries AS native
COPY --from=opencv /opt/opencv/4.9 /opt/opencv/4.9
ENV CMAKE_PREFIX_PATH=/opt/opencv/4.9:/usr/local/Poco:/opt/ros/noetic \
    PKG_CONFIG_PATH=/opt/opencv/4.9/lib/pkgconfig:/opt/ros/noetic/lib/pkgconfig:/usr/local/lib64/pkgconfig:/usr/local/lib/pkgconfig
COPY --chmod=0755 src/luciole-euler/install-bridges.sh /tmp/install-bridges.sh
RUN --mount=type=bind,from=bridge-sources,target=/sources /tmp/install-bridges.sh

FROM scratch AS developer-tools
ADD https://conda.anaconda.org/conda-forge/linux-aarch64/tree-sitter-cli-0.27.3-h4f14f73_0.conda /tree-sitter.conda
ADD https://github.com/sharkdp/fd/releases/download/v10.3.0/fd-v10.3.0-aarch64-unknown-linux-musl.tar.gz /fd.tar.gz
ADD https://github.com/sharkdp/bat/releases/download/v0.25.0/bat-v0.25.0-aarch64-unknown-linux-musl.tar.gz /bat.tar.gz
ADD https://github.com/BurntSushi/ripgrep/releases/download/15.1.0/ripgrep-15.1.0-aarch64-unknown-linux-gnu.tar.gz /rg.tar.gz
ADD https://github.com/tianon/gosu/releases/download/1.17/gosu-arm64 /gosu
ADD https://ftp.gnu.org/gnu/parallel/parallel-20250522.tar.bz2 /parallel.tar.bz2

FROM native AS development
ENV PATH="/opt/python/bin:/usr/local/bin:${PATH}" PIP_DISABLE_PIP_VERSION_CHECK=1
COPY --from=models /opt/python /opt/python
COPY --from=models /opt/onnxscript /opt/onnxscript
RUN echo /opt/python/lib > /etc/ld.so.conf.d/python311.conf && ldconfig \
    && printf '#!/bin/bash\nexec /opt/onnxscript/bin/python -E "$@"\n' > /usr/local/bin/onnxscript-python \
    && chmod 0755 /usr/local/bin/onnxscript-python
COPY --chmod=0755 src/luciole-euler/install-developer-tools.sh /tmp/install-developer-tools.sh
RUN --mount=type=bind,from=developer-tools,target=/tools /tmp/install-developer-tools.sh

COPY --chmod=0755 vendor/image-kit/scripts/dev/cmake.sh /tmp/cmake.sh
RUN /tmp/cmake.sh --version 4.3.2 \
    --sha256 377079ab739f5765176f427609d9a2015b756ea20d5cba908d279c3731a2f481
COPY --chmod=0755 vendor/image-kit/scripts/dev/micromamba.sh /tmp/micromamba.sh
RUN /tmp/micromamba.sh --version 2.10.0-0 \
    --sha256-arm64 3bb56786e21b9b24024f599fe9185b4a59dc3f9f59937a42311ee583adbbb23c

COPY --chmod=0755 vendor/image-kit/scripts/system/user.sh /tmp/user.sh
# DNF supplies sudo and shadow. The shared group parser accepts lowercase names only.
ARG HWHIAI_GID=1001
RUN sed -i -e '/^apt-get /d' -e 's/^passwd --lock /usermod --lock /' /tmp/user.sh \
    && /tmp/user.sh --username luciole --uid 1000 --gid 1000 \
    && groupadd --gid "${HWHIAI_GID}" HwHiAiUser \
    && usermod -aG HwHiAiUser luciole \
    && chmod 0400 /etc/shadow
COPY --chmod=0755 vendor/image-kit/scripts/system/workspace.sh /tmp/workspace.sh
RUN /tmp/workspace.sh --path /work --owner luciole

COPY --chmod=0755 vendor/image-kit/scripts/dev/devshell.sh /tmp/devshell.sh
# DNF supplies zsh. Avoid PAM prompts during the shell change.
RUN sed -i -e '/^run_as_root apt-get /d' -e 's/run_as_root chsh /run_as_root usermod /' /tmp/devshell.sh \
    && sed -i '/TSInstallSync!/d' /tmp/devshell.sh
USER luciole
ENV HOME=/home/luciole
WORKDIR /home/luciole
RUN sudo -n test -r /etc/shadow \
    && touch "$HOME/.bashrc" && /tmp/devshell.sh --enabled true \
    && nvim --headless "+Lazy load nvim-treesitter" \
        "+lua require('nvim-treesitter').install({'lua','vim','vimdoc','c','cpp','python','javascript'}):wait(300000)" +qa \
    && test -s "$HOME/.local/share/nvim/site/parser/cpp.so"
COPY vendor/image-kit/assets/.pre-commit-config.yaml /tmp/.pre-commit-config.yaml
COPY --chmod=0755 vendor/image-kit/scripts/dev/precommit.sh /tmp/precommit.sh
RUN /tmp/precommit.sh --config /tmp/.pre-commit-config.yaml

USER root
ENV HOME=/root
WORKDIR /root
ARG SSH_MODE=key-only
COPY --chmod=0755 vendor/image-kit/scripts/system/ssh.sh /tmp/ssh.sh
# Use the common SSH policy with the DNF-installed OpenSSH server.
RUN mkdir -p /etc/ssh/sshd_config.d \
    && sed -i '1i Include /etc/ssh/sshd_config.d/*.conf' /etc/ssh/sshd_config \
    && sed -i '/apt-get /d' /tmp/ssh.sh \
    && /tmp/ssh.sh --user luciole --mode "${SSH_MODE}" \
    && rm -f /etc/ssh/ssh_host_*_key /etc/ssh/ssh_host_*_key.pub

FROM scratch AS compat-sources
ADD https://github.com/microsoft/onnxruntime/releases/download/v1.18.1/onnxruntime-linux-aarch64-1.18.1.tgz /onnxruntime.tgz
ADD https://codeload.github.com/gabime/spdlog/tar.gz/refs/tags/v1.11.0 /spdlog.tar.gz
ADD https://codeload.github.com/redis/hiredis/tar.gz/refs/tags/v1.0.2 /hiredis.tar.gz
ADD https://archives.boost.io/release/1.65.0/source/boost_1_65_0.tar.bz2 /boost.tar.bz2
ADD https://codeload.github.com/ros/console_bridge/tar.gz/refs/tags/0.4.4 /console_bridge.tar.gz

FROM system AS compat
COPY --chmod=0755 src/luciole-euler/install-compat.sh /tmp/install-compat.sh
RUN --mount=type=bind,from=compat-sources,target=/sources /tmp/install-compat.sh

FROM scratch AS cann-installers
ADD https://ascend-repo.obs.cn-east-2.myhuaweicloud.com/CANN/CANN%208.5.0/Ascend-cann-toolkit_8.5.0_linux-aarch64.run /toolkit.run
ADD https://ascend-repo.obs.cn-east-2.myhuaweicloud.com/CANN/CANN%208.5.0/Ascend-cann-910b-ops_8.5.0_linux-aarch64.run /910b-ops.run
ADD https://ascend-repo.obs.cn-east-2.myhuaweicloud.com/CANN/CANN%208.5.0/Ascend-cann-nnal_8.5.0_linux-aarch64.run /nnal.run

FROM development AS cann
# Isolate the Toolkit's protobuf 3.20.0 from the default AMCT environment.
COPY src/luciole-cross-dev/atc-requirements.txt /tmp/atc-requirements.txt
RUN python -m venv /opt/cann-python \
    && /opt/cann-python/bin/python -m pip install --no-cache-dir -r /tmp/atc-requirements.txt
COPY --chmod=0755 src/luciole-euler/install-cann.sh /tmp/install-cann.sh
RUN --mount=type=bind,from=cann-installers,target=/installers /tmp/install-cann.sh
COPY --chmod=0755 src/luciole-euler/atc.sh /usr/local/bin/atc

# AMCT ACL must be installed into the same Toolkit as the 910B operators.
RUN --mount=type=bind,from=models,source=/tmp/amct_acl,target=/tmp/amct_acl \
    bash /tmp/amct_acl/cann-amct_acl_8.5.0_linux-aarch64.run --quiet --run \
        --install-path=/usr/local/Ascend

COPY --from=compat /opt/compat/lib /opt/compat/lib
RUN echo /opt/compat/lib > /etc/ld.so.conf.d/euler-compat.conf && ldconfig

# The Ascend runtime mounts these driver directories after the image is built.
ENV LD_LIBRARY_PATH="${LD_LIBRARY_PATH}:/usr/local/Ascend/driver/lib64:/usr/local/Ascend/driver/lib64/common:/usr/local/Ascend/driver/lib64/driver"
COPY --chmod=0755 vendor/image-kit/scripts/integrations/ascend-environment.sh /tmp/ascend-environment.sh
RUN /tmp/ascend-environment.sh \
    && printf '%s\n' 'export PATH="/opt/python/bin:/usr/local/bin:$PATH"' \
        "export PKG_CONFIG_PATH=${PKG_CONFIG_PATH}" >> /etc/profile.d/ascend-dev.sh \
    && echo '. /etc/profile.d/ascend-dev.sh' >> /etc/zshenv

COPY --chmod=0755 vendor/image-kit/scripts/system/finalize-mirror.sh /tmp/finalize-mirror.sh
RUN /tmp/finalize-mirror.sh --mirror upstream && rm -f /tmp/*.sh /tmp/*requirements.txt /tmp/.pre-commit-config.yaml
COPY --chmod=0755 vendor/image-kit/assets/docker-entrypoint.sh /usr/local/bin/docker-entrypoint
COPY --chmod=0755 src/luciole-euler/entrypoint.sh /usr/local/bin/euler-entrypoint
ENV SSH_MODE=${SSH_MODE} SSH_USER=luciole HOME=/home/luciole XDG_RUNTIME_DIR=/run/user/1000 \
    PATH="/home/luciole/.local/bin:${PATH}"
USER luciole
WORKDIR /work
EXPOSE 22
ENTRYPOINT ["/usr/local/bin/euler-entrypoint"]
CMD ["zsh"]
