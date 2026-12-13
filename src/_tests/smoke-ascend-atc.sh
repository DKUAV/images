#!/bin/bash
# Exercise CANN conversion and AMCT calibration without an NPU.

# The Bash test override lets the smoke test exercise the SSH modes independently.
# shellcheck disable=SC1091
source /etc/profile.d/ascend-dev.sh

compile_onnx() {
    local soc=$1 model=$2 output=$3
    atc --model="$model" --framework=5 --output="$output" --soc_version="$soc" \
        --input_shape='x:1,16,8,8' && test -s "$output.om"
}

ascend_atc_smoke() (
    work=$(mktemp -d) || exit 1
    trap 'rm -rf -- "$work"' EXIT
    cd "$work" && mkdir calibration || exit 1

    /opt/amct/bin/python -E - <<'PY' || exit 1
import amct_onnx
import numpy as np
import onnx
from onnx import TensorProto, helper, numpy_helper

assert amct_onnx.AMCT_SO is not None, "AMCT custom operators could not be loaded"
shape = [1, 16, 8, 8]
rng = np.random.default_rng(42)
weights = rng.normal(0, 0.2, (16, 16, 3, 3)).astype(np.float32)
graph = helper.make_graph(
    [helper.make_node("Conv", ["x", "weights"], ["y"], name="conv", pads=[1] * 4)],
    "smoke",
    [helper.make_tensor_value_info("x", TensorProto.FLOAT, shape)],
    [helper.make_tensor_value_info("y", TensorProto.FLOAT, shape)],
    [numpy_helper.from_array(weights, "weights")],
)
model = helper.make_model(graph, opset_imports=[helper.make_opsetid("", 13)])
onnx.checker.check_model(model)
onnx.save(model, "model.onnx")
rng.normal(size=shape).astype("<f4").tofile("calibration/000.bin")
PY

    amct_onnx calibration --model model.onnx --save_path int8 \
        --input_shape 'x:1,16,8,8' --data_dir calibration --data_types float32 \
        --calibration_config /opt/ascend-atc/calibration.cfg || exit 1
    test -s int8_fake_quant_model.onnx || exit 1
    /opt/amct/bin/python -E -c 'import onnx; assert any(
        node.op_type == "AscendQuant"
        for node in onnx.load("int8_deploy_model.onnx").graph.node
    ), "AMCT deploy graph has no AscendQuant node"' || exit 1
    for soc in Ascend910B2 Ascend310B4; do
        printf 'Compiling floating-point and INT8 OM for %s\n' "$soc"
        compile_onnx "$soc" model.onnx "baseline-$soc" || exit 1
        compile_onnx "$soc" int8_deploy_model.onnx "int8-$soc" || exit 1
    done
)

opencv_smoke() (
    work=$(mktemp -d) || exit 1
    trap 'rm -rf -- "$work"' EXIT
    cd "$work" || exit 1
    cat > CMakeLists.txt <<'CMAKE'
# =============================================================================
# CMakeLists.txt
# Verify the default OpenCV package in the ATC runtime
# Usage: cmake -S . -B build
# =============================================================================
cmake_minimum_required(VERSION 3.16)
project(atc_smoke LANGUAGES CXX)
find_package(OpenCV 4.9.0 EXACT CONFIG REQUIRED COMPONENTS core imgproc imgcodecs)
add_executable(probe probe.cc)
target_link_libraries(probe PRIVATE opencv_core opencv_imgproc opencv_imgcodecs)
CMAKE
    cat > probe.cc <<'CPP'
/**
 * @file probe.cc
 * @brief Exercise the native OpenCV libraries in both filesystems.
 */
#include <string>
#include <vector>

#include <opencv2/core.hpp>
#include <opencv2/imgcodecs.hpp>
#include <opencv2/imgproc.hpp>

/** @brief Check header and runtime versions and round-trip a resized image. */
int main() {
  if (std::string(CV_VERSION) != "4.9.0" || cv::getVersionString() != CV_VERSION) {
    return 1;
  }
  cv::Mat image(2, 2, CV_8UC3, cv::Scalar(10, 20, 30));
  cv::Mat resized;
  cv::resize(image, resized, cv::Size(4, 4));
  std::vector<unsigned char> png;
  if (!cv::imencode(".png", resized, png)) return 1;
  return cv::norm(cv::imdecode(png, cv::IMREAD_COLOR), resized, cv::NORM_INF) == 0 ? 0 : 1;
}
CPP
    cmake -S . -B build && cmake --build build && build/probe || exit 1
    ldd build/probe | grep -F 'libopencv_core.so.409 =>' || exit 1
    local root=${ATC_SUBMISSION_ROOTFS:?}
    test ! -e "$root/opt/aip" || exit 1
    test -f "$root/usr/lib/cmake/opencv4/OpenCVConfig.cmake" || exit 1
    chroot "$root" /usr/bin/g++ -x c++ - -I/usr/include/opencv4 \
        -lopencv_imgcodecs -lopencv_imgproc -lopencv_core -o /tmp/callback-smoke < probe.cc || exit 1
    chroot "$root" /tmp/callback-smoke || exit 1
    chroot "$root" /usr/bin/ldd /tmp/callback-smoke | grep -F 'libopencv_core.so.409 =>'
)

header "CANN 8.5.0 conversion and CPU calibration"
assert_cmd "AMCT ACL library is installed in the Toolkit" \
    test -s "${ASCEND_TOOLKIT_HOME}/lib64/libamctacl.so"
assert_cmd "Compile floating-point and INT8 OM for 910B2 and 310B4 using the same ATC" ascend_atc_smoke

header "ATC service runtime"
assert_cmd "Bubblewrap is present in the CANN runtime" bwrap --version
assert_cmd "OpenCV 4.9.0 C++ in the runtime and callback rootfs" opencv_smoke
assert_cmd "API and SQLite transactions in the ONNX environment" /opt/onnx/bin/python -I -c '
import sqlite3, tempfile
import fastapi, uvicorn
with tempfile.TemporaryDirectory() as directory:
    with sqlite3.connect(directory + "/test.db") as db:
        assert db.execute("pragma journal_mode=wal").fetchone() == ("wal",)
        db.execute("create table jobs(id integer primary key)")
        assert db.execute("insert into jobs default values returning id").fetchone() == (1,)
'

header "ONNX tools and MindStudio Probe"
assert_cmd "ONNX environment dependencies are consistent" /opt/onnx/bin/python -E -m pip check
assert_cmd "onnx-python ignores CANN PYTHONPATH" onnx-python -c '
import sys, onnx
assert sys.prefix == "/opt/onnx"
assert not any("/usr/local/Ascend" in path for path in sys.path)
print(onnx.__version__)
'
assert_cmd "msprobe CLI runs directly with CANN PYTHONPATH set" msprobe --help
assert_cmd "onnxsim CLI runs directly with CANN PYTHONPATH set" onnxsim --help
assert_cmd "onnxslim CLI runs directly with CANN PYTHONPATH set" onnxslim --help
# shellcheck source=src/_tests/onnx-tools.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/onnx-tools.sh" || exit 1

header "OM inference and benchmarking"
assert_cmd "AIS Bench CLI loads the ACL runtime" python3.11 -m ais_bench --help

header "Development tools"
# shellcheck source=src/_tests/ascend-python-tools.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/ascend-python-tools.sh" || exit 1
for interpreter in python3.11 /opt/amct/bin/python /opt/onnx/bin/python; do
    assert_ascend_python_tools "$interpreter"
    assert_cmd "OpenCV 4.9.0 ($interpreter)" "$interpreter" -E -c \
        'import cv2; assert cv2.__version__ == "4.9.0", cv2.__version__'
done
assert_cmd "Vendor Python data and interactive tools" python3.11 -E -c '
import bs4, IPython, matplotlib, openpyxl, pandas, plottable
import polars, python_calamine, rich, seaborn
'
vendor_scripts=$(python3.11 -E -c 'import sysconfig; print(sysconfig.get_path("scripts"))')
for tool in uv uvx ty; do
    assert_cmd "${tool} comes from vendor Python" \
        test "$(command -v "$tool")" -ef "${vendor_scripts}/${tool}"
done
for tool in zsh nvim git rg clangd eza starship uv uvx ty micromamba witr; do
    assert_cmd "${tool} CLI" "$tool" --version
done
assert_cmd "tmux CLI" tmux -V
assert_cmd "fzf CLI" "${HOME}/.fzf/bin/fzf" --version
assert_cmd "Sheldon CLI" "${HOME}/.local/bin/sheldon" --version
assert_cmd "zoxide CLI" "${HOME}/.local/bin/zoxide" --version
assert_cmd "zsh login restores ATC and vendor Python" env -i HOME="$HOME" PATH=/usr/bin:/bin zsh -ls <<'ZSH'
command -v atc &&
    test -r "${ASCEND_TOOLKIT_HOME}/lib64/libamctacl.so" &&
    python3.11 -c 'import sys; assert sys.version_info[:2] == (3, 11); assert sys.prefix.startswith("/usr/local/python3.11.")'
ZSH

key_only_ssh_smoke() (
    local key_dir
    key_dir=$(mktemp -d) || exit 1
    trap 'pkill -x sshd || true; : > /root/.ssh/authorized_keys; rm -rf -- "$key_dir"' EXIT
    ssh-keygen -q -t ed25519 -N '' -f "${key_dir}/id_ed25519" || exit 1
    : >/root/.ssh/authorized_keys || exit 1
    /usr/local/bin/ascend-atc-entrypoint true || exit 1
    local -a ssh_command=(ssh -n -F /dev/null -o BatchMode=yes -o ConnectTimeout=5 -o IdentitiesOnly=yes
        -o StrictHostKeyChecking=accept-new -o "UserKnownHostsFile=${key_dir}/known_hosts"
        -i "${key_dir}/id_ed25519" root@127.0.0.1)
    if "${ssh_command[@]}" true; then
        echo "SSH accepted an unauthorized key" >&2
        exit 1
    fi
    cat "${key_dir}/id_ed25519.pub" >/root/.ssh/authorized_keys || exit 1
    "${ssh_command[@]}" \
        'test -r "${ASCEND_TOOLKIT_HOME}/lib64/libamctacl.so" && command -v atc'
)

header "Entrypoint and SSH"
assert_cmd "SSH defaults to key-only" test "${SSH_MODE}" = key-only
assert_cmd "Entry point loads CANN with SSH disabled" \
    env -u ASCEND_TOOLKIT_HOME SSH_MODE=disabled /usr/local/bin/ascend-atc-entrypoint bash -s <<'BASH'
test -r "${ASCEND_TOOLKIT_HOME}/lib64/libamctacl.so" && command -v atc
BASH
assert_cmd "Root can log in and use CANN after adding a key to a running container" key_only_ssh_smoke

smoke_summary
