#!/bin/bash
# Generate the same ONNX fixture for CPU inference and CANN model conversion.

write_relu_model() {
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
