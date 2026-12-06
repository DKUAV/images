#!/bin/bash
# Exercise CPU inference, native libraries, cross-built OpenCV, and devshell over SSH.

source "$(dirname "${BASH_SOURCE[0]}")/cpu-dev-onnx.sh" || exit 1

python_vision_smoke() {
    python3 - <<'PYTHON'
import cv2
import numpy as np
import onnxruntime as ort

session = ort.InferenceSession("relu.onnx", providers=["CPUExecutionProvider"])
x = np.linspace(-1, 1, num=1024, dtype=np.float32).reshape(1, 16, 8, 8)
np.testing.assert_array_equal(session.run(["y"], {"x": x})[0], np.maximum(x, 0))
image = np.arange(16, dtype=np.uint8).reshape(4, 4)
encoded, payload = cv2.imencode(".png", image)
assert encoded
np.testing.assert_array_equal(cv2.imdecode(payload, cv2.IMREAD_GRAYSCALE), image)
PYTHON
}

write_cpp_probes() {
    cat > inference.cc <<'CPP'
/** @file inference.cc
 *  @brief Verify the native and cross-compiled ONNX Runtime C++ SDKs.
 */
#include <array>
#include <cstdint>

#include <onnxruntime_cxx_api.h>

/** @brief Evaluate a ReLU and check positive and negative outputs. */
int main() {
    Ort::Env env(ORT_LOGGING_LEVEL_ERROR, "relu-smoke");
    Ort::SessionOptions options;
    Ort::Session session(env, "relu.onnx", options);
    auto memory = Ort::MemoryInfo::CreateCpu(OrtArenaAllocator, OrtMemTypeDefault);
    std::array<float, 1024> values{2.0f, -3.0f};
    const std::array<int64_t, 4> shape{1, 16, 8, 8};
    const char* input_name = "x";
    const char* output_name = "y";
    auto input = Ort::Value::CreateTensor<float>(
        memory, values.data(), values.size(), shape.data(), shape.size());
    auto outputs = session.Run(Ort::RunOptions{nullptr}, &input_name, &input, 1,
                               &output_name, 1);
    const auto* values_out = outputs[0].GetTensorData<float>();
    return values_out[0] == 2.0f && values_out[1] == 0.0f ? 0 : 1;
}
CPP
    cat > vision.cc <<'CPP'
/** @file vision.cc
 *  @brief Verify OpenCV core, image processing and image codecs.
 */
#include <cstdint>
#include <vector>

#include <opencv2/core.hpp>
#include <opencv2/imgcodecs.hpp>
#include <opencv2/imgproc.hpp>

/** @brief Check header/runtime agreement and grayscale PNG round-tripping. */
int main() {
    if (cv::getVersionString() != CV_VERSION) {
        return 1;
    }
    const cv::Mat rgb(2, 3, CV_8UC3, cv::Scalar(13, 13, 13));
    cv::Mat gray;
    cv::cvtColor(rgb, gray, cv::COLOR_BGR2GRAY);
    std::vector<std::uint8_t> png;
    if (!cv::imencode(".png", gray, png)) {
        return 1;
    }
    const auto decoded = cv::imdecode(png, cv::IMREAD_GRAYSCALE);
    return !decoded.empty() && cv::countNonZero(gray != decoded) == 0 ? 0 : 1;
}
CPP
    cat > CMakeLists.txt <<'CMAKE'
# =============================================================================
# CMakeLists.txt
# Build sample programs against the installed ONNX Runtime and OpenCV C++ SDKs
# Usage: cmake -S . -B native -G Ninja
# =============================================================================
cmake_minimum_required(VERSION 3.16)
project(cpu_sdk_probes LANGUAGES CXX)

find_package(OpenCV CONFIG REQUIRED COMPONENTS core imgproc imgcodecs)
file(WRITE "${CMAKE_BINARY_DIR}/opencv-config.txt" "${OpenCV_CONFIG}\n")

# Select the ONNX Runtime SDK for the compiler's target architecture
set(onnxruntime_sdk "/opt/onnxruntime/${CMAKE_SYSTEM_PROCESSOR}")

add_executable(inference inference.cc)
target_compile_features(inference PRIVATE cxx_std_17)
target_include_directories(inference PRIVATE "${onnxruntime_sdk}/include")
target_link_libraries(inference PRIVATE "${onnxruntime_sdk}/lib/libonnxruntime.so")

add_executable(vision vision.cc)
target_link_libraries(vision PRIVATE opencv_core opencv_imgproc opencv_imgcodecs)
CMAKE
}

native_cpp_smoke() {
    cmake -S . -B native -G Ninja &&
        dpkg-query -S "$(cat native/opencv-config.txt)" | grep '^libopencv-dev:' &&
        cmake --build native && ./native/inference && ./native/vision
}

opencv_compat_smoke() {
    local library dependencies
    cmake -S . -B opencv-compat -G Ninja \
        -DOpenCV_DIR=/opt/opencv/4.9/lib/cmake/opencv4 -DCMAKE_SKIP_RPATH=ON &&
        cmake --build opencv-compat --target vision &&
        readelf -d opencv-compat/vision | grep -F 'Shared library: [libopencv_core.so.409]' &&
        ./opencv-compat/vision &&
        test -f /opt/opencv/4.9/lib/libopencv_ovis.so.409 &&
        test -f /opt/opencv/4.9/lib/libopencv_ximgproc.so.409 || return 1

    for library in /opt/opencv/4.9/lib/libopencv_*.so.409; do
        dependencies=$(ldd -r "$library") || return 1
        if grep -Eq 'not found|undefined symbol' <<< "$dependencies"; then
            printf '%s\n%s\n' "$library" "$dependencies" >&2
            return 1
        fi
    done
}

boost_console_bridge_smoke() {
    cat > boost_console_bridge.cc <<'CPP'
/** @file boost_console_bridge.cc
 *  @brief Verify the native Boost and console_bridge development libraries.
 */
#include <boost/filesystem/path.hpp>
#include <console_bridge/console.h>

/** @brief Log a message and check Boost.Filesystem path handling. */
int main() {
    CONSOLE_BRIDGE_logInform("Boost and console_bridge smoke test");
    return boost::filesystem::path("smoke/probe").filename().string() == "probe" ? 0 : 1;
}
CPP
    g++ -std=c++17 boost_console_bridge.cc -o boost_console_bridge \
        -lboost_filesystem -lconsole_bridge && ./boost_console_bridge
}

cross_cpp_smoke() {
    cmake -S . -B arm64 -G Ninja \
        -DCMAKE_TOOLCHAIN_FILE=/opt/toolchains/aarch64-linux-gnu.cmake \
        -DCMAKE_SKIP_RPATH=ON &&
        grep '^/opt/opencv/aarch64/' arm64/opencv-config.txt && cmake --build arm64 &&
        readelf -h arm64/inference | grep 'Machine:.*AArch64' &&
        readelf -h arm64/vision | grep 'Machine:.*AArch64' &&
        readelf -d arm64/inference | grep 'Shared library:.*libonnxruntime.so' &&
        readelf -d arm64/vision | grep 'Shared library:.*libopencv_core.so'
}

ssh_smoke() {
    ssh-keygen -q -t ed25519 -N '' -f "$work_dir/id_ed25519" &&
        cat "$work_dir/id_ed25519.pub" >> "$HOME/.ssh/authorized_keys" &&
        ssh -n -F /dev/null -o BatchMode=yes -o ConnectTimeout=5 -o IdentitiesOnly=yes \
            -o StrictHostKeyChecking=accept-new -o "UserKnownHostsFile=$work_dir/known_hosts" \
            -i "$work_dir/id_ed25519" luciole@127.0.0.1 \
            'python3 -c "import cv2, onnxruntime" && command -v nvim && cmake --version'
}

work_dir=$(mktemp -d) || exit 1
trap 'rm -rf -- "$work_dir"' EXIT
cd "$work_dir" || exit 1
write_relu_model && write_cpp_probes || exit 1

header "CPU inference and OpenCV"
assert_cmd "Python OpenCV and ONNX Runtime run on CPU" python_vision_smoke
assert_cmd "Native C++ OpenCV and ONNX Runtime link and run" native_cpp_smoke
assert_cmd "OpenCV 4.9 and contrib libraries resolve the native .409 ABI" opencv_compat_smoke
assert_cmd "CMake cross-links the ARM64 OpenCV and ONNX Runtime SDKs" cross_cpp_smoke

header "Developer environment"
assert_cmd "Native Boost and console_bridge link and run" boost_console_bridge_smoke
assert_cmd_contains "Default user" luciole id -un
assert_cmd "SSH defaults to key-only" test "${SSH_MODE}" = key-only
assert_cmd_contains "Root SSH is disabled" "permitrootlogin no" sudo -n sshd -T -C user=root,host=localhost,addr=127.0.0.1
assert_cmd "Public-key SSH exposes the developer tools" ssh_smoke
assert_cmd_contains "Developer Python" 'Python 3.11.' python3 --version
assert_cmd "Python packages resolve consistently" python3 -m pip check
assert_cmd "Python environment excludes PyTorch" python3 -c \
    'import importlib.util; assert importlib.util.find_spec("torch") is None'
assert_cmd "CUDA and ROS tools are absent" bash -c '! command -v nvcc && ! command -v ros2'
for tool in zsh nvim eza starship clang clang-format clang-tidy lldb pre-commit uv ty ninja micromamba witr; do
    assert_cmd "$tool runs" "$tool" --version
done
assert_cmd "Oh My Zsh installed" test -d "$HOME/.oh-my-zsh"
assert_cmd "Node and pnpm run in the developer shell" bash -c '. "$HOME/.nvm/nvm.sh" && node --version && pnpm --version'
assert_path_executable "fzf installed" "$HOME/.fzf/bin/fzf"
assert_path_executable "zoxide installed" "$HOME/.local/bin/zoxide"
assert_path_executable "Sheldon installed" "$HOME/.local/bin/sheldon"
assert_cmd "Pre-commit hook cache populated" bash -c \
    'test -n "$(find "$HOME/.cache/pre-commit" -mindepth 1 -maxdepth 2 -print -quit)"'

smoke_summary
