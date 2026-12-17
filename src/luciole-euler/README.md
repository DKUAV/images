# luciole-euler

[中文](README_zh.md) · [Image index](../../README.md)

Native ARM64 development and OM inference on Ascend 910B3. The image starts with a digest-pinned `openeuler/openeuler:22.03` and installs CANN 8.5.0 Toolkit, 910B operators, NNAL and AMCT ACL. The host supplies the driver and Ascend container runtime. Verify driver and firmware compatibility with CANN 8.5.0 before use.

## Run

After publication the Compose service pulls `ghcr.io/dkuav/luciole-euler:cann8.5.0-910b-openeuler22.03-py3.11`. Run from the repository root on the server. The example initializes a new SSH key directory. Use an existing prepared directory via `SSH_CONFIG_DIR` to preserve an existing key list.

```bash
cd src/luciole-euler
mkdir -p mount configs
touch configs/bash_history configs/zsh_history
sudo chown 1000:1000 mount configs/bash_history configs/zsh_history
sudo install -d -o 1000 -g 1000 -m 0700 secret
sudo install -o 1000 -g 1000 -m 0600 ~/.ssh/id_ed25519.pub secret/authorized_keys
getent group HwHiAiUser
stat -c "%g %n" /dev/davinci0 /dev/davinci_manager
docker compose pull
docker compose up -d
docker compose exec app id
docker compose exec app zsh
```

The service uses device 0 by default. Set `ASCEND_VISIBLE_DEVICES` before starting it to change the selection. The container runs as `luciole` (1000:1000) with passwordless sudo in `/work`. SSH accepts keys only on `127.0.0.1:8103` and mounts the SSH directory read-only. Only put authorized public keys there. Workspace files and both shell histories persist on the host. MySQL and NTP do not start automatically.

Connect with `ssh -p 8103 luciole@127.0.0.1`. For existing mounts, give UID 1000 write access to workspace files and histories and ownership of the SSH directory and key list (0700/0600).

The supplementary group `HwHiAiUser` defaults to GID 1001. Before starting, compare it with the numeric group ID of the selected NPU device on the host. If they differ, rebuild with the device GID in `image.yml` under `build_args.HWHIAI_GID` (direct Docker builds use `--build-arg HWHIAI_GID=<gid>`).

## Model tools

Run inside the container with your own ONNX file. Add model-specific input shapes and preprocessing as needed.

```bash
python -c 'import cv2, acl, onnx, onnxruntime, amct_onnx'
atc --framework=5 --model=model.onnx --soc_version=Ascend910B3 --output=model
python -m ais_bench --model model.om --device 0
```

Python 3.11 in `/opt/python` combines AMCT ONNX 0.23.2, ONNX 1.14.0, ONNX Runtime 1.16.0, NumPy 1.24.4, protobuf 3.20.3, the ONNX editing tools, MindStudio Probe, AIS Bench and the common developer packages. Use `amct_onnx calibration --help` for calibration options. The `atc` wrapper uses `/opt/cann-python` for the vendor protobuf pin. Run `onnxscript-python` for ONNX Script, which requires a newer ONNX. DNF and ROS keep the distribution interpreter.

CANN's `op-compile-tool` lists `getopt`, `inspect` and `multiprocessing` as installable packages. These are standard library modules. The smoke checks their imports and treats only those three vendor metadata warnings as expected. Run `python -E -m pip check` to check the default Python packages separately.

## Native libraries and tools

- The build downloads GNU Parallel 20250522 with up to two attempts per mirror and checks SHA-256 before extraction. It tries the University of Waterloo, GNU's mirror redirector and Huawei Cloud in order.
- `/opt/compat/lib` also provides `libonnxruntime.so.1.18.1` (CPU), `libspdlog.so.1.11` (1.11.0) and `libhiredis.so.1.0.0` (1.0.2). AMCT continues to use Python ONNX Runtime 1.16.0.
- Existing ARM64 binaries can load `libboost_*.so.1.65.0` (excluding Python, MPI and parallel graph) and `libconsole_bridge.so.0.4` (0.4.4) from `/opt/compat/lib` through the loader cache. New builds keep the distribution headers and linker names.
- Include `acl/acl.h` from `$ASCEND_HOME_PATH/include` and link `-L"$ASCEND_HOME_PATH/lib64" -lascendcl` for C++. Python ACL is available as `acl` on a configured host.
- Native CMake and pkg-config select OpenCV 4.9.0 with contrib at `/opt/opencv/4.9`. Python uses the corresponding `opencv-contrib-python` wheel. The Noetic C++ bridges `cv_bridge` and `rosconsole_bridge` live under `/opt/ros/noetic`.
- Qt 5 includes Quick, Charts, Multimedia, SVG and WebEngine. SP4 lacks native WebEngine RPMs for this architecture. The build extracts Fedora 34 Qt 5.15.2 packages and keeps their legacy ICU, re2 and VPX libraries in `/opt/qt-webengine`. Use WebEngine for compiling trusted applications only. Its archived Chromium is unsuitable for untrusted content.
- [RPM selections](packages.txt) include Boost, Eigen, PCL, Poco, FFmpeg, GStreamer, MySQL and PostgreSQL development libraries. OpenBLAS and LAPACK supply the numerical interfaces requested through ATLAS. The build adds pugixml, cpprestsdk, libpqxx, GStreamer Qt and x264 plugins, Meld and the Luciole networking libraries from source.
- GCC 12 leads the compiler search path. The explicit names `gcc-12` and `g++-12` are also available. CMake 4.3.2 and the system CMake are both available. The `luciole` development shell includes Zsh, Neovim, tmux, Git LFS, Clang, micromamba, uv, Ruff, ty and pre-commit.

## Verification

The build checks passwordless sudo as `luciole` before installing the developer shell.

Follow the [native build instructions](../../README.md) with target `luciole-euler/cann8.5.0-910b-openeuler22.03-py3.11` on Linux ARM64. The required [CPU smoke](../_tests/smoke-euler.sh) tests SSH, the development stack, C++ linking, AMCT calibration and conversion of both floating-point and INT8 models. It cannot verify device execution.

From the image directory on a compatible server, run the [hardware test](../_tests/npu-euler.sh) to query board 0 with `npu-smi info -t board -i 0`, load an OM with Python ACL and verify inference numerically.

The loader searches `/usr/local/Ascend/driver/lib64` and its `common` and `driver` subdirectories. If `libc_sec.so` is missing, run `find /usr/local/Ascend/driver -name libc_sec.so` on the host and in the container. Check the Ascend runtime mounts if only the host has the library.

```bash
docker compose exec -T app bash < ../_tests/npu-euler.sh
```
