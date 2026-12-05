# syntax=docker/dockerfile:1.7@sha256:a57df69d0ea827fb7266491f2813635de6f17269be881f696fbfdf2d83dda33e

ARG BASE_TAG=ubuntu20.04
ARG BASE_IMAGE=ghcr.io/dkuav/luciole-cpu-dev:${BASE_TAG}

FROM scratch AS cann-packages
ADD --checksum=sha256:2cd6412133f1388761051f94f7f59ce428ba2836335ac37dbfd1b96dc6eca5b9 \
    https://ascend-repo.obs.cn-east-2.myhuaweicloud.com/CANN/CANN%208.5.0/Ascend-cann-toolkit_8.5.0_linux-x86_64.run /cann-toolkit.run
ADD --checksum=sha256:ad6f10e0d899059ab78fae7c6b6877926e025ab5d78369126ebe4bb4e98591b8 \
    https://ascend-repo.obs.cn-east-2.myhuaweicloud.com/CANN/CANN%208.5.0/Ascend-cann-310b-ops_8.5.0_linux-x86_64.run /cann-310b-ops.run

FROM ${BASE_IMAGE}
USER root

# Use the upstream archive during builds and keep the inherited user mirrors.
RUN sed 's@mirrors.aliyun.com/ubuntu@azure.archive.ubuntu.com/ubuntu@g' \
        /etc/apt/sources.list > /tmp/cann-apt.list \
    && apt-get -o Dir::Etc::sourcelist=/tmp/cann-apt.list -o Dir::Etc::sourceparts=- update \
    && apt-get -o Dir::Etc::sourcelist=/tmp/cann-apt.list -o Dir::Etc::sourceparts=- \
        install -y --no-install-recommends libnuma1 libxml2 \
    && rm -rf /var/lib/apt/lists/* /tmp/cann-apt.list

COPY src/luciole-cann-dev/atc-requirements.txt /tmp/atc-requirements.txt
RUN export UV_PYTHON_INSTALL_DIR=/opt/uv/python UV_PYTHON_DOWNLOADS=never UV_NO_CACHE=1 \
    && uv venv --managed-python --python 3.11 --seed /opt/cann-python \
    && uv pip install --python /opt/cann-python/bin/python --requirement /tmp/atc-requirements.txt \
    && rm /tmp/atc-requirements.txt

COPY --chmod=0755 src/luciole-cann-dev/install-cann.sh /tmp/install-cann.sh
RUN --network=none --mount=type=bind,from=cann-packages,source=/cann-toolkit.run,target=/tmp/cann-toolkit.run \
    --mount=type=bind,from=cann-packages,source=/cann-310b-ops.run,target=/tmp/cann-310b-ops.run \
    /tmp/install-cann.sh && rm /tmp/install-cann.sh
COPY --chmod=0755 src/luciole-cann-dev/atc.sh /usr/local/bin/atc

ARG USERNAME=luciole
USER ${USERNAME}
