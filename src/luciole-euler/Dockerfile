# syntax=docker/dockerfile:1.7@sha256:a57df69d0ea827fb7266491f2813635de6f17269be881f696fbfdf2d83dda33e

ARG BASE_IMAGE=openeuler/openeuler:22.03@sha256:3a32205b66ee48eb18d323b16ccee61abb95be342e45125c8519b36200023d80
FROM ${BASE_IMAGE} AS system
ENV HOME=/root LANG=en_US.UTF-8 TZ=Asia/Shanghai EDITOR=vim VISUAL=vim

# Keep the release's signed SP4 repositories and their system Python.
ADD --checksum=sha256:006e79d37c10e74c24df6d07c4efc4176515cec009daa5ed493b06f5b6ef39c1 \
    https://repo.openeuler.org/openEuler-22.03-LTS-SP4/OS/aarch64/RPM-GPG-KEY-openEuler /tmp/openEuler.key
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
ADD --checksum=sha256:563d2a1b2a5ba5d5409b5ecd05a0e1bf9b028cf3e6a6f0c87a5dc8dc3f2d9182 \
    https://www.python.org/ftp/python/3.11.14/Python-3.11.14.tgz /python.tar.gz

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

ADD --checksum=sha256:aa93c0e093214cc3a5172f369d594ea67efb4cee8dcd7eb81416987ee453ab83 \
    https://ascend-repo.obs.cn-east-2.myhuaweicloud.com/CANN/CANN%208.5.0/Ascend-cann-amct_8.5.0_linux-aarch64.tar.gz /tmp/amct.tar.gz

# Supply verified ORT headers so AMCT's setup does not download them itself.
ADD --checksum=sha256:637d059cd1b9c20500c40c9edf6377dedfd74c09ad2497c0fe963cf4fd6033c2 \
    https://cdn.jsdelivr.net/gh/microsoft/onnxruntime@v1.16.0/include/onnxruntime/core/session/onnxruntime_cxx_api.h /tmp/amct_onnx_op/inc/onnxruntime_cxx_api.h
ADD --checksum=sha256:919f6287d4b4bfd96e005d78c6c312cce49f4738b1151cc86b4e532a6f796c97 \
    https://cdn.jsdelivr.net/gh/microsoft/onnxruntime@v1.16.0/include/onnxruntime/core/session/onnxruntime_cxx_inline.h /tmp/amct_onnx_op/inc/onnxruntime_cxx_inline.h
ADD --checksum=sha256:3dec2d05c0fdddc02b131d207c30e8dc0dd9aa8a640f30249d32a52898c687c5 \
    https://cdn.jsdelivr.net/gh/microsoft/onnxruntime@v1.16.0/include/onnxruntime/core/session/onnxruntime_c_api.h /tmp/amct_onnx_op/inc/onnxruntime_c_api.h
ADD --checksum=sha256:a33934b0ce34ecd98faeb99f1b8ddf4a215e9a0801b0e291cb6dcf7c0726e630 \
    https://cdn.jsdelivr.net/gh/microsoft/onnxruntime@v1.16.0/include/onnxruntime/core/session/onnxruntime_session_options_config_keys.h /tmp/amct_onnx_op/inc/onnxruntime_session_options_config_keys.h
ADD --checksum=sha256:ecdcb4a53176c8b3bbcf674788fcf5ec923fb2b5c762c3f6cfb56fdb6c259aa1 \
    https://cdn.jsdelivr.net/gh/microsoft/onnxruntime@v1.16.0/include/onnxruntime/core/session/onnxruntime_float16.h /tmp/amct_onnx_op/inc/onnxruntime_float16.h

RUN --network=none tar -xzf /tmp/amct.tar.gz -C /tmp ./amct_acl ./amct_onnx \
    && python -m pip install --no-deps /tmp/amct_onnx/amct_onnx-0.23.2-py3-none-linux_aarch64.whl \
    && tar -xzf /tmp/amct_onnx/amct_onnx_op.tar.gz -C /tmp \
    && cd /tmp/amct_onnx_op \
    && python setup.py build \
    && python -m pip check \
    && python -c "import amct_onnx, cv2, onnx, onnxruntime, onnxsim, onnxslim, onnxoptimizer, onnx_graphsurgeon, onnxconverter_common" \
    && /opt/onnxscript/bin/python -c "import onnxscript"

FROM scratch AS opencv-sources
ADD --checksum=sha256:ddf76f9dffd322c7c3cb1f721d0887f62d747b82059342213138dc190f28bc6c \
    https://codeload.github.com/opencv/opencv/tar.gz/refs/tags/4.9.0 /opencv-4.9.0.tar.gz
ADD --checksum=sha256:8952c45a73b75676c522dd574229f563e43c271ae1d5bbbd26f8e2b6bc1a4dae \
    https://codeload.github.com/opencv/opencv_contrib/tar.gz/refs/tags/4.9.0 /opencv-contrib-4.9.0.tar.gz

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
ADD --checksum=sha256:6f788ec1b5b6c28469850a8bdd6dada604889a48cb8b27bdaf1338ff05587a24 \
    https://archives.fedoraproject.org/pub/archive/fedora/linux/releases/34/Everything/aarch64/os/Packages/q/qt5-qtwebengine-5.15.2-9.fc34.aarch64.rpm /qt5-qtwebengine-5.15.2-9.rpm
ADD --checksum=sha256:e033b5e8dbbcaaaaeadc7ff020bfb15fc46d00e07a9a0e891e37e7c6c17a7e13 \
    https://archives.fedoraproject.org/pub/archive/fedora/linux/releases/34/Everything/aarch64/os/Packages/q/qt5-qtwebengine-devel-5.15.2-9.fc34.aarch64.rpm /qt5-qtwebengine-devel-5.15.2-9.rpm
ADD --checksum=sha256:c3d399b2d3d721740fa0df17da4f559905ac804f1ebd63c8b0ca2159fdd58c11 \
    https://archives.fedoraproject.org/pub/archive/fedora/linux/releases/34/Everything/aarch64/os/Packages/q/qt5-qtwebengine-devtools-5.15.2-9.fc34.aarch64.rpm /qt5-qtwebengine-devtools-5.15.2-9.rpm
ADD --checksum=sha256:e8a306804903de20148853ce6dad39eb6dec86a5b9303dd9f1d2507d06257b92 \
    https://archives.fedoraproject.org/pub/archive/fedora/linux/releases/34/Everything/aarch64/os/Packages/l/libicu-67.1-6.fc34.aarch64.rpm /libicu-67.1-6.rpm
ADD --checksum=sha256:319e76e75f0af8b5d92eff7aaf7f253d0929cece14312a835d52b94d8cb78605 \
    https://archives.fedoraproject.org/pub/archive/fedora/linux/releases/34/Everything/aarch64/os/Packages/l/libvpx-1.9.0-3.fc34.aarch64.rpm /libvpx-1.9.0-3.rpm
ADD --checksum=sha256:11eecbfb95eb7f8ded686ba0408aa941f0f89017b18ba9b651da97ee1e9545df \
    https://archives.fedoraproject.org/pub/archive/fedora/linux/releases/34/Everything/aarch64/os/Packages/r/re2-20190801-8.fc34.aarch64.rpm /re2-20190801-8.rpm

FROM system AS qt
COPY --chmod=0755 src/luciole-euler/install-webengine.sh /tmp/install-webengine.sh
RUN --mount=type=bind,from=webengine-rpms,target=/rpms /tmp/install-webengine.sh

FROM scratch AS library-sources
ADD --checksum=sha256:b39647064d9e28297a34278bfb897092bf33b7c487906ddfc094c9e8868bddcb \
    https://codeload.github.com/zeux/pugixml/tar.gz/refs/tags/v1.15 /pugixml.tar.gz
ADD --checksum=sha256:e37d5774c39f6c802e32d7f418e88b8e530404fb54758516e884fc0ebdee6da4 \
    https://codeload.github.com/jtv/libpqxx/tar.gz/refs/tags/7.9.2 /libpqxx.tar.gz
ADD --checksum=sha256:4b0d14e5bfe77ce419affd253366e861968ae6ef2c35ae293727c1415bd145c8 \
    https://codeload.github.com/microsoft/cpprestsdk/tar.gz/refs/tags/v2.10.19 /cpprestsdk.tar.gz
ADD --checksum=sha256:6ce889d85ecdc2d8fa07408d6787e7352510750daa66b5ad44aacb47bea76755 \
    https://codeload.github.com/zaphoyd/websocketpp/tar.gz/refs/tags/0.8.2 /websocketpp.tar.gz
ADD --checksum=sha256:b6e50e3a9bbcd56ee6ec71c33aa8332cc9c926b0c1fae995aac8b3040ebe39b0 \
    https://gstreamer.freedesktop.org/src/gst-plugins-good/gst-plugins-good-1.18.4.tar.xz /gstgood.tar.xz
ADD --checksum=sha256:218df0ce0d31e8ca9cdeb01a3b0c573172cc9c21bb3d41811c7820145623d13c \
    https://gstreamer.freedesktop.org/src/gst-plugins-ugly/gst-plugins-ugly-1.18.4.tar.xz /gstugly.tar.xz
ADD --checksum=sha256:46a0a713fbcd1b153b377a1e0757c8ce255c9822467658eacfbd89b1e92316ef \
    https://download.gnome.org/sources/meld/3.22/meld-3.22.2.tar.xz /meld.tar.xz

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
ADD --checksum=sha256:046f3bac5dcdaea5678bf5e6be10d895bbd670cc16c7b97ba4c1a6b661f8557e \
    https://codeload.github.com/ros-perception/vision_opencv/tar.gz/refs/tags/1.16.2 /vision_opencv.tar.gz
ADD --checksum=sha256:f40c5293a36ac78808041cd77056a2287d1e104e88ee0458c27139779929daaa \
    https://codeload.github.com/ros/rosconsole_bridge/tar.gz/refs/tags/0.5.5 /rosconsole_bridge.tar.gz

FROM libraries AS native
COPY --from=opencv /opt/opencv/4.9 /opt/opencv/4.9
ENV CMAKE_PREFIX_PATH=/opt/opencv/4.9:/usr/local/Poco:/opt/ros/noetic \
    PKG_CONFIG_PATH=/opt/opencv/4.9/lib/pkgconfig:/opt/ros/noetic/lib/pkgconfig:/usr/local/lib64/pkgconfig:/usr/local/lib/pkgconfig
COPY --chmod=0755 src/luciole-euler/install-bridges.sh /tmp/install-bridges.sh
RUN --mount=type=bind,from=bridge-sources,target=/sources /tmp/install-bridges.sh

FROM scratch AS developer-tools
ADD --checksum=sha256:5ee94fdb0715fe284b445927a714b74b41d84451e7e0319ba28bbd1f4500955a \
    https://conda.anaconda.org/conda-forge/linux-aarch64/tree-sitter-cli-0.27.3-h4f14f73_0.conda /tree-sitter.conda
ADD --checksum=sha256:996b9b1366433b211cb3bbedba91c9dbce2431842144d925428ead0adf32020b \
    https://github.com/sharkdp/fd/releases/download/v10.3.0/fd-v10.3.0-aarch64-unknown-linux-musl.tar.gz /fd.tar.gz
ADD --checksum=sha256:ee0f12cf6006a79cf4ccf75d2ddcf9f6ba124644503244b1af909c2f72a2a9f7 \
    https://github.com/sharkdp/bat/releases/download/v0.25.0/bat-v0.25.0-aarch64-unknown-linux-musl.tar.gz /bat.tar.gz
ADD --checksum=sha256:2b661c6ef508e902f388e9098d9c4c5aca72c87b55922d94abdba830b4dc885e \
    https://github.com/BurntSushi/ripgrep/releases/download/15.1.0/ripgrep-15.1.0-aarch64-unknown-linux-gnu.tar.gz /rg.tar.gz
ADD --checksum=sha256:c3805a85d17f4454c23d7059bcb97e1ec1af272b90126e79ed002342de08389b \
    https://github.com/tianon/gosu/releases/download/1.17/gosu-arm64 /gosu
ADD --checksum=sha256:b4b28f475f8cff8bb6ed4b03cc5a67041f18fc73fa256923b23181b56afdb2cb \
    https://ftp.gnu.org/gnu/parallel/parallel-20250522.tar.bz2 /parallel.tar.bz2

FROM native AS development
ENV PATH="/opt/python/bin:/usr/local/bin:/root/.local/bin:${PATH}" PIP_DISABLE_PIP_VERSION_CHECK=1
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

WORKDIR /root
COPY --chmod=0755 vendor/image-kit/scripts/dev/devshell.sh /tmp/devshell.sh
# DNF supplies zsh. Avoid PAM prompts during the shell change.
RUN sed -i -e '/^run_as_root apt-get /d' -e 's/run_as_root chsh /run_as_root usermod /' /tmp/devshell.sh \
    && sed -i '/TSInstallSync!/d' /tmp/devshell.sh \
    && touch /root/.bashrc && /tmp/devshell.sh --enabled true \
    && nvim --headless "+Lazy load nvim-treesitter" \
        "+lua require('nvim-treesitter').install({'lua','vim','vimdoc','c','cpp','python','javascript'}):wait(300000)" +qa \
    && test -s /root/.local/share/nvim/site/parser/cpp.so
COPY vendor/image-kit/assets/.pre-commit-config.yaml /tmp/.pre-commit-config.yaml
COPY --chmod=0755 vendor/image-kit/scripts/dev/precommit.sh /tmp/precommit.sh
RUN /tmp/precommit.sh --config /tmp/.pre-commit-config.yaml

ARG SSH_MODE=key-only
COPY --chmod=0755 vendor/image-kit/scripts/system/ssh.sh /tmp/ssh.sh
# Use the common SSH policy with the DNF-installed OpenSSH server.
RUN mkdir -p /etc/ssh/sshd_config.d \
    && sed -i '1i Include /etc/ssh/sshd_config.d/*.conf' /etc/ssh/sshd_config \
    && sed -i '/apt-get /d' /tmp/ssh.sh \
    && /tmp/ssh.sh --user root --mode "${SSH_MODE}" \
    && rm -f /etc/ssh/ssh_host_*_key /etc/ssh/ssh_host_*_key.pub

FROM scratch AS cann-installers
ADD --checksum=sha256:bd702440a2b3bf1e0a07d321ed5cb55c181e954a82d0b8edd4b13039b37ef929 \
    https://ascend-repo.obs.cn-east-2.myhuaweicloud.com/CANN/CANN%208.5.0/Ascend-cann-toolkit_8.5.0_linux-aarch64.run /toolkit.run
ADD --checksum=sha256:e7857be90f80c400b434e33fc5ad8ac477ec5684bf7c26fcb0aa839fb3742e32 \
    https://ascend-repo.obs.cn-east-2.myhuaweicloud.com/CANN/CANN%208.5.0/Ascend-cann-910b-ops_8.5.0_linux-aarch64.run /910b-ops.run
ADD --checksum=sha256:138e473bc17e6cdfa0a34121ad3b96f0abe230e1b7787dd0957459a368cb8d77 \
    https://ascend-repo.obs.cn-east-2.myhuaweicloud.com/CANN/CANN%208.5.0/Ascend-cann-nnal_8.5.0_linux-aarch64.run /nnal.run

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

COPY --chmod=0755 vendor/image-kit/scripts/integrations/ascend-environment.sh /tmp/ascend-environment.sh
RUN /tmp/ascend-environment.sh \
    && printf '%s\n' 'export PATH="/opt/python/bin:/usr/local/bin:$PATH"' \
        "export PKG_CONFIG_PATH=${PKG_CONFIG_PATH}" >> /etc/profile.d/ascend-dev.sh \
    && echo '. /etc/profile.d/ascend-dev.sh' >> /etc/zshenv

COPY --chmod=0755 vendor/image-kit/scripts/system/finalize-mirror.sh /tmp/finalize-mirror.sh
RUN /tmp/finalize-mirror.sh --mirror upstream && rm -f /tmp/*.sh /tmp/*requirements.txt /tmp/.pre-commit-config.yaml
COPY --chmod=0755 vendor/image-kit/assets/docker-entrypoint.sh /usr/local/bin/docker-entrypoint
COPY --chmod=0755 src/luciole-euler/entrypoint.sh /usr/local/bin/euler-entrypoint
ENV SSH_MODE=${SSH_MODE} SSH_USER=root
WORKDIR /work
EXPOSE 22
ENTRYPOINT ["/usr/local/bin/euler-entrypoint"]
CMD ["zsh"]
