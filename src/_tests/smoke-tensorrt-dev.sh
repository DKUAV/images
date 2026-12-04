#!/bin/bash
# Exercise x86 inference, Ascend model conversion, and ARM64 SDK linking.

make_onnx() {
    python3 - <<'PYTHON'
import onnx
from onnx import TensorProto, helper

shape = [1, 16, 8, 8]
graph = helper.make_graph(
    [helper.make_node("Relu", ["x"], ["y"], name="relu")],
    "relu",
    [helper.make_tensor_value_info("x", TensorProto.FLOAT, shape)],
    [helper.make_tensor_value_info("y", TensorProto.FLOAT, shape)],
)
model = helper.make_model(graph, opset_imports=[helper.make_opsetid("", 13)])
onnx.checker.check_model(model)
onnx.save(model, "relu.onnx")
PYTHON
}

python_ort_smoke() {
    python3 - <<'PYTHON'
import numpy as np
import onnxruntime as ort

x = np.linspace(-1, 1, num=1024, dtype=np.float32).reshape(1, 16, 8, 8)
session = ort.InferenceSession("relu.onnx", providers=["CPUExecutionProvider"])
np.testing.assert_array_equal(session.run(["y"], {"x": x})[0], np.maximum(x, 0))
PYTHON
}

write_cpp_probes() {
    cat > ort.cc <<'CPP'
/** @file ort.cc
 *  @brief Exercise ONNX Runtime's C++ development files with a ReLU model.
 */
#include <array>

#include <onnxruntime_cxx_api.h>

/** @brief Run the fixture and check both a positive and a negative input. */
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
    cat > acl.cc <<'CPP'
/** @file acl.cc
 *  @brief Link the AscendCL initialization API for ARM64.
 */
#include <acl/acl.h>

/** @brief Initialize AscendCL when executed on a compatible target. */
int main() { return aclInit(nullptr) == ACL_SUCCESS ? 0 : 1; }
CPP
    cat > trt.cc <<'CPP'
/** @file trt.cc
 *  @brief Check TensorRT headers and its native linker library.
 */
#include <NvInfer.h>
#include <NvOnnxParser.h>

/** @brief Check the TensorRT library version and load the ONNX Parser. */
int main() {
    return getInferLibVersion() == NV_TENSORRT_VERSION && getNvOnnxParserVersion() > 0
               ? 0 : 1;
}
CPP
    cat > CMakeLists.txt <<'CMAKE'
# =============================================================================
# CMakeLists.txt
# Link both SDK probes against the supplied ARM64 libraries
# Usage: cmake -S . -B arm64 -DCMAKE_TOOLCHAIN_FILE=/opt/toolchains/aarch64-linux-gnu.cmake
# =============================================================================
cmake_minimum_required(VERSION 3.16)
project(arm64_sdk_probe LANGUAGES CXX)

add_executable(ort-arm64 ort.cc)
target_include_directories(ort-arm64 PRIVATE /opt/onnxruntime/aarch64/include)
target_link_libraries(ort-arm64 PRIVATE /opt/onnxruntime/aarch64/lib/libonnxruntime.so)

add_executable(acl-arm64 acl.cc)
target_include_directories(acl-arm64 PRIVATE /usr/local/Ascend/cann/include)
target_link_libraries(acl-arm64 PRIVATE /usr/local/Ascend/cann/runtime/lib64/stub/aarch64/libascendcl.so)
CMAKE
}

native_cpp_smoke() {
    g++ -std=c++17 -I/opt/onnxruntime/x86_64/include ort.cc \
        -L/opt/onnxruntime/x86_64/lib -lonnxruntime -o ort-native && ./ort-native
}

cross_cpp_smoke() {
    cmake -S . -B arm64 -G Ninja \
        -DCMAKE_TOOLCHAIN_FILE=/opt/toolchains/aarch64-linux-gnu.cmake \
        -DCMAKE_SKIP_RPATH=ON && cmake --build arm64 &&
        readelf -h arm64/ort-arm64 | grep -q 'Machine:.*AArch64' &&
        readelf -h arm64/acl-arm64 | grep -q 'Machine:.*AArch64' &&
        readelf -d arm64/ort-arm64 | grep -q 'Shared library:.*libonnxruntime.so' &&
        readelf -d arm64/acl-arm64 | grep -q 'Shared library:.*libascendcl.so'
}

compile_310b() {
    atc --model=relu.onnx --framework=5 --output=relu-310b \
        --soc_version=Ascend310B4 --input_shape='x:1,16,8,8' && test -s relu-310b.om
}

gpu_smoke() {
    trtexec --onnx=relu.onnx --saveEngine=relu.engine --skipInference &&
        test -s relu.engine &&
        trtexec --loadEngine=relu.engine --duration=0 --warmUp=0 --iterations=1
}

ssh_smoke() {
    ssh-keygen -q -t ed25519 -N '' -f "$work_dir/id_ed25519" &&
        cat "$work_dir/id_ed25519.pub" >> "$HOME/.ssh/authorized_keys" &&
        ssh -n -F /dev/null -o BatchMode=yes -o ConnectTimeout=5 -o IdentitiesOnly=yes \
            -o StrictHostKeyChecking=accept-new -o "UserKnownHostsFile=$work_dir/known_hosts" \
            -i "$work_dir/id_ed25519" luciole@127.0.0.1 \
            'python -c "import onnxruntime" && command -v atc && nvcc --version'
}

work_dir=$(mktemp -d) || exit 1
trap 'rm -rf -- "$work_dir"' EXIT
cd "$work_dir" || exit 1
make_onnx && write_cpp_probes || exit 1

header "CUDA and CPU inference"
assert_cmd_contains "CUDA compiler version" 'release 12.9' nvcc --version
assert_cmd "TensorRT CLI" trtexec --help
assert_cmd "TensorRT C++ SDK links and matches the installed library" bash -c \
    'g++ -std=c++17 -I/usr/local/cuda/include trt.cc -lnvinfer -lnvonnxparser -o trt-native && ./trt-native'
assert_cmd "ONNX Runtime evaluates ReLU with the CPU provider" python_ort_smoke
assert_cmd "ONNX Runtime C++ SDK links and runs inference" native_cpp_smoke

header "Ascend 310B model conversion and ARM64 application linking"
assert_cmd "ATC compiles a ReLU OM for Ascend310B4" compile_310b
assert_cmd "CMake cross-links ONNX Runtime and AscendCL as AArch64 applications" cross_cpp_smoke

header "Developer environment"
assert_cmd_contains "Default user" luciole id -un
assert_cmd "SSH defaults to public-key login" test "${SSH_MODE}" = key-only
assert_cmd "Public-key SSH exposes the developer interpreter, ATC, and CUDA" ssh_smoke
assert_cmd "Python requirements resolve consistently" python3 -m pip check
assert_cmd "Python environment excludes PyTorch" python3 -c \
    'import importlib.util; assert importlib.util.find_spec("torch") is None'
for tool in nvim clang pre-commit uv ninja micromamba; do
    assert_cmd "${tool} runs" "$tool" --version
done

if [ "${TENSORRT_GPU_SMOKE:-0}" = 1 ]; then
    header "NVIDIA GPU inference"
    assert_cmd "Build, load and execute an engine on the GPU" gpu_smoke
fi

smoke_summary
