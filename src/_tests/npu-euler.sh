#!/bin/bash
# Run only inside the image on an Ascend 910B3 host.
set -eo pipefail
id
test "$(id -un)" = luciole
id -Gn | grep -qw HwHiAiUser
# docker compose exec does not run the image entrypoint.
# shellcheck disable=SC1091
source /etc/profile.d/ascend-dev.sh
set -u
npu-smi info -t board -i 0

work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
cd "$work"
python - <<'PY'
import onnx
from onnx import TensorProto, helper

shape = [1, 16, 8, 8]
graph = helper.make_graph(
    [helper.make_node("Add", ["x", "x"], ["y"])],
    "double",
    [helper.make_tensor_value_info("x", TensorProto.FLOAT, shape)],
    [helper.make_tensor_value_info("y", TensorProto.FLOAT, shape)],
)
model = helper.make_model(graph, opset_imports=[helper.make_opsetid("", 13)])
onnx.checker.check_model(model)
onnx.save(model, "double.onnx")
PY
atc --framework=5 --model=double.onnx --soc_version=Ascend910B3 --output=double

python - <<'PY'
import acl

assert acl.init() == 0
assert acl.rt.set_device(0) == 0
model_id, status = acl.mdl.load_from_file("double.om")
assert status == 0, status
assert acl.mdl.unload(model_id) == 0
assert acl.rt.reset_device(0) == 0
assert acl.finalize() == 0
PY

python - <<'PY'
import numpy as np
from ais_bench.infer.interface import InferSession

session = InferSession(0, "double.om")
x = np.arange(1024, dtype=np.float32).reshape(1, 16, 8, 8)
y, = session.infer([x])
np.testing.assert_array_equal(y, x + x)
print("910B3 OM load and inference passed")
PY
