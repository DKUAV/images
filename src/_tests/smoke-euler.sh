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

compile_910b3() (
    work=$(mktemp -d) || exit 1
    trap 'rm -rf -- "$work"' EXIT
    cd "$work" && mkdir calibration || exit 1

    python - <<'PY' || exit 1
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

    printf 'batch_num: 1\nactivation_offset: true\n' > calibration.cfg || exit 1
    amct_onnx calibration --model model.onnx --save_path int8 \
        --input_shape 'x:1,16,8,8' --data_dir calibration --data_types float32 \
        --calibration_config calibration.cfg || exit 1
    test -s int8_fake_quant_model.onnx || exit 1
    python -c 'import onnx; assert any(
        node.op_type == "AscendQuant"
        for node in onnx.load("int8_deploy_model.onnx").graph.node
    ), "AMCT deploy graph has no AscendQuant node"' || exit 1
    compile_onnx Ascend910B3 model.onnx baseline || exit 1
    compile_onnx Ascend910B3 int8_deploy_model.onnx int8 || exit 1
)

native_smoke() (
    work=$(mktemp -d) || exit 1
    trap 'rm -rf -- "$work"' EXIT
    cd "$work" || exit 1
    cat > CMakeLists.txt <<'CMAKE'
# =============================================================================
# CMakeLists.txt
# Check the native Qt, OpenCV, ROS and AscendCL developer paths
# Usage: cmake -S . -B build
# =============================================================================
cmake_minimum_required(VERSION 3.16)
project(euler_smoke LANGUAGES CXX)

find_package(OpenCV 4.9.0 EXACT CONFIG REQUIRED COMPONENTS core ximgproc)
find_package(Qt5 REQUIRED COMPONENTS Charts Multimedia QuickControls2 Svg WebEngineWidgets)
find_package(Poco REQUIRED COMPONENTS Foundation)
find_package(pugixml REQUIRED)
find_package(libpqxx REQUIRED)
find_package(cpprestsdk REQUIRED)

add_executable(probe probe.cc)
target_link_libraries(probe PRIVATE
  opencv_core opencv_ximgproc Qt5::WebEngineWidgets Poco::Foundation
  pugixml::pugixml libpqxx::pqxx cpprestsdk::cpprest
)
CMAKE
    cat > probe.cc <<'CPP'
/**
 * @file probe.cc
 * @brief Link Qt WebEngine and run a contrib operation without a display.
 */
#include <string>

#include <QWebEngineView>
#include <opencv2/core.hpp>
#include <opencv2/ximgproc.hpp>

/** @brief Exercise a Qt symbol and match OpenCV headers to native libraries. */
int main() {
  if (!QWebEngineView::staticMetaObject.className()) return 1;
  cv::Mat result;
  cv::ximgproc::thinning(cv::Mat::zeros(5, 5, CV_8U), result);
  return cv::getVersionString() == "4.9.0" && !result.empty() ? 0 : 1;
}
CPP
    cmake -S . -B build && cmake --build build && build/probe || exit 1
    ldd build/probe | grep -F 'libopencv_core.so.409 => /opt/opencv/4.9/' || exit 1
    g++-12 -x c++ - -I"$ASCEND_HOME_PATH/include" -L"$ASCEND_HOME_PATH/lib64" \
        -Wl,--allow-shlib-undefined -lascendcl -o acl-probe <<'CPP' || exit 1
#include <acl/acl.h>

/** @brief Link the C++ OM loader without initializing a device on CI. */
int main() {
  uint32_t model_id = 0;
  return aclmdlLoadFromFile("example.om", &model_id);
}
CPP
    readelf -d acl-probe | grep -F libascendcl.so
)

header "Native ARM64 development"
assert_cmd_contains "OpenEuler 22.03" 22.03 cat /etc/os-release
assert_cmd "Native architecture" test "$(uname -m)" = aarch64
assert_cmd "Link AscendCL and exercise Qt, OpenCV and contrib" native_smoke
assert_cmd "OpenCV pkg-config version" test "$(pkg-config --modversion opencv4)" = 4.9.0
assert_cmd "ROS console bridge" test -s /opt/ros/noetic/lib/librosconsole_bridge.so
assert_cmd "Load legacy C++ libraries by SONAME" python -c '
import ctypes
from pathlib import Path

directory = Path("/opt/compat/lib")
names = {path.name for path in directory.glob("libboost_*.so.1.65.0")}
assert {"libboost_system.so.1.65.0", "libboost_filesystem.so.1.65.0"} <= names
for name in sorted(names | {
    "libconsole_bridge.so.0.4",
    "libonnxruntime.so.1.18.1",
    "libspdlog.so.1.11",
    "libhiredis.so.1.0.0",
}):
    ctypes.CDLL(name)
'
assert_cmd "Driver library search paths" bash -c '
for path in /usr/local/Ascend/driver/lib64{,/common,/driver}; do
    [[ ":${LD_LIBRARY_PATH}:" == *":$path:"* ]] || exit 1
done'
assert_cmd "ROS OpenCV bridge" test -s /opt/ros/noetic/lib/libcv_bridge.so
for plugin in qmlglsink x264enc avdec_h264; do
    assert_cmd "$plugin" gst-inspect-1.0 "$plugin"
done

check_toolkit_dependencies() {
    local report
    python -c 'import getopt, inspect, multiprocessing' || return 1
    # CANN 8.5.0 declares three Python standard modules as distributions.
    if ! report=$(python -m pip check); then
        printf '%s\n' "$report"
        test -n "$report" && ! grep -qvE \
            '^op-compile-tool 0\.1\.0 requires (getopt|inspect|multiprocessing), which is not installed\.$' <<< "$report"
    fi
}

header "Default Python, calibration and conversion"
assert_cmd "Default Python dependency consistency" python -E -m pip check
assert_cmd "Toolkit dependency consistency" check_toolkit_dependencies
assert_cmd "Python 3.11 tools together" python -c '
import sys, cv2, amct_onnx, onnx, onnxruntime, onnxoptimizer, onnxsim, onnxslim
import onnx_graphsurgeon, onnxconverter_common, numpy, scipy
assert sys.version_info[:2] == (3, 11)
assert cv2.__version__ == "4.9.0" and hasattr(cv2, "ximgproc")
assert onnx.__version__ == "1.14.0"
'
assert_cmd "ONNX Script" onnxscript-python -c 'import onnxscript'
assert_cmd "MindStudio Probe" msprobe --help
assert_cmd "Python ACL and inference wheels are available" python -c '
from importlib.util import find_spec
for name in ("acl", "aclruntime", "ais_bench"):
    assert find_spec(name) is not None, name
'
assert_cmd "AMCT ACL" test -s "$ASCEND_TOOLKIT_HOME/lib64/libamctacl.so"
assert_cmd "Compile both floating-point and calibrated INT8 models for Ascend910B3" compile_910b3

header "Developer shell"
assert_cmd "Default user is luciole" test "$(id -un)" = luciole
assert_cmd "Developer home" test "$HOME" = /home/luciole
assert_cmd "Writable workspace" test -w /work
assert_cmd "Passwordless sudo" sudo -n test -r /etc/shadow
assert_cmd_contains "NPU group membership" HwHiAiUser id -Gn
for tool in git zsh nvim rg fd bat clangd cmake gcc-12 ruff ty uv pre-commit micromamba sheldon zoxide eza starship witr; do
    assert_cmd "$tool" "$tool" --version
done
assert_cmd "tmux" tmux -V
assert_cmd_contains "GNU Parallel version" 20250522 /usr/local/bin/parallel --version
assert_cmd "fzf" "$HOME/.fzf/bin/fzf" --version
assert_cmd "Zsh restores CANN and Python" env -i HOME="$HOME" PATH=/usr/bin:/bin zsh -lc \
    'test "$(command -v atc)" = /usr/local/bin/atc && python -c "import cv2, amct_onnx"'

key_only_ssh_smoke() (
    local key_dir
    key_dir=$(mktemp -d) || exit 1
    trap 'sudo -n pkill -x sshd || true; : > "$HOME/.ssh/authorized_keys"; rm -rf -- "$key_dir"' EXIT
    ssh-keygen -q -t ed25519 -N '' -f "${key_dir}/id_ed25519" || exit 1
    : >"$HOME/.ssh/authorized_keys" || exit 1
    /usr/local/bin/euler-entrypoint true || exit 1
    local -a ssh_command=(ssh -n -F /dev/null -o BatchMode=yes -o ConnectTimeout=5 -o IdentitiesOnly=yes
        -o StrictHostKeyChecking=accept-new -o "UserKnownHostsFile=${key_dir}/known_hosts"
        -i "${key_dir}/id_ed25519" luciole@127.0.0.1)
    if "${ssh_command[@]}" true; then
        echo "SSH accepted an unauthorized key" >&2
        exit 1
    fi
    cat "${key_dir}/id_ed25519.pub" >"$HOME/.ssh/authorized_keys" || exit 1
    "${ssh_command[@]}" \
        'id -Gn | grep -qw HwHiAiUser && sudo -n true &&
         test -r "${ASCEND_TOOLKIT_HOME}/lib64/libamctacl.so" && test "$(command -v atc)" = /usr/local/bin/atc && python -c "import cv2, amct_onnx"'
)

header "Entrypoint and SSH"
assert_cmd "SSH defaults to key-only" test "${SSH_MODE}" = key-only
assert_cmd "Entry point loads CANN with SSH disabled" \
    env -u ASCEND_TOOLKIT_HOME SSH_MODE=disabled /usr/local/bin/euler-entrypoint bash -s <<'BASH'
test -r "${ASCEND_TOOLKIT_HOME}/lib64/libamctacl.so" && command -v atc
BASH
assert_cmd "luciole can log in and use CANN after adding a key to a running container" key_only_ssh_smoke

smoke_summary
