"""Exercise shared installer arguments and SSH policy without system changes.

Notes
-----
Privileged commands are replaced with shell functions before running script text.
"""

import shutil
import subprocess
from pathlib import Path
from unittest.mock import patch

import pytest

ROOT = Path(__file__).resolve().parents[3]


@pytest.mark.parametrize("install_status,check_status", [(0, 0), (1, 0), (0, 1)])
def test_peft_constraints(
    bash: str, tmp_path: Path, install_status: int, check_status: int
) -> None:
    """Retain parent pins except approved auxiliary packages and fail on errors.

    Parameters
    ----------
    bash : str
        Bash executable.
    tmp_path : pathlib.Path
        Isolated constraints directory.
    install_status, check_status : int
        Simulated pip installation and dependency-check exit codes.
    """
    original = (
        "torch==2.10.0+cpu\ntorch_npu==2.10.0.post7\n"
        "attrs==26.1.0\nNumPy==2.5.4\nscipy==1.18.1\n"
        "decorator==5.3.1\npsutil==7.2.2\n"
        "vendor-package==1.0\nattrs-extra==2.0\n"
    )
    base = tmp_path / "base-constraints.txt"
    base.write_text(original, encoding="utf-8", newline="\n")
    dockerfile = (ROOT / "src/ascend-peft/Dockerfile").read_text(encoding="utf-8")
    command = dockerfile.split(
        "RUN --mount=type=cache,target=/tmp/pip-cache,mode=0777 \\\n", 1
    )[1].split("\nCOPY", 1)[0]
    command = command.replace("/opt/image-python", tmp_path.as_posix()).replace(
        "/usr/local/bin/ascend-pip-check", "mock_check"
    )
    preamble = f"""
python3() {{ printf '%s\\n' "$@"; return {install_status}; }}
mock_check() {{ echo dependency-check; return {check_status}; }}
"""
    result = run_script(bash, preamble + command, [])
    assert result.returncode == (install_status or check_status), result.stderr
    assert base.read_text(encoding="utf-8") == original
    effective = (tmp_path / "peft-constraints.txt").read_text(encoding="utf-8")
    assert effective == (
        "torch==2.10.0+cpu\ntorch_npu==2.10.0.post7\n"
        "vendor-package==1.0\nattrs-extra==2.0\n"
    )
    assert f"--constraint\n{tmp_path.as_posix()}/peft-constraints.txt" in result.stdout
    assert "--requirement\n/tmp/image-scripts/peft-requirements.txt" in result.stdout
    assert (
        "--requirement\n/tmp/image-scripts/python-dev-requirements.txt" in result.stdout
    )
    assert "--no-deps" not in result.stdout
    assert ("dependency-check" in result.stdout) == (install_status == 0)


@pytest.mark.parametrize(
    "changed", [None, "torch", "torch-npu", "vendor-package", "attrs", "triton-ascend"]
)
def test_peft_parent_smoke(changed: str | None) -> None:
    """Reject unapproved parent changes and incorrect auxiliary or Triton pins.

    Parameters
    ----------
    changed : str or None
        Package with an unexpected installed version, or a compatible environment.
    """
    smoke = (ROOT / "src/_tests/smoke-ascend-peft.sh").read_text(encoding="utf-8")
    code = smoke.split(
        'assert_cmd "PEFT metadata and protected parent packages" python3 -c \'\n', 1
    )[1].split("\n'", 1)[0]
    base = (
        "torch==2.10.0+cpu\ntorch_npu==2.10.0.post7\nvendor-package==1.0\n"
        "attrs==26.1.0\nnumpy==2.5.4\nscipy==1.18.1\n"
        "decorator==5.3.1\npsutil==7.2.2\n"
    )
    installed = {
        "torch": "2.10.0+cpu",
        "torch-npu": "2.10.0.post7",
        "vendor-package": "1.0",
        "attrs": "24.2.0",
        "numpy": "1.26.4",
        "scipy": "1.13.1",
        "decorator": "5.1.1",
        "psutil": "6.0.0",
        "triton-ascend": "3.6.0",
    }
    if changed is not None:
        installed[changed] = "0.0.0"
    with (
        patch.object(Path, "read_text", return_value=base),
        patch(
            "importlib.metadata.version", side_effect=lambda name: installed.get(name)
        ),
    ):
        if changed is None:
            exec(code, {})
        else:
            with pytest.raises(
                AssertionError, match=changed if changed != "triton-ascend" else None
            ):
                exec(code, {})


@pytest.fixture
def bash() -> str:
    """Locate Bash for isolated script execution.

    Returns
    -------
    str
        Git Bash on Windows, or the system Bash elsewhere.
    """
    for candidate in ("C:/h/Git/bin/bash.exe", "C:/Program Files/Git/bin/bash.exe"):
        if Path(candidate).is_file():
            return candidate
    executable = shutil.which("bash")
    if executable is None:
        pytest.skip()
    return executable


def run_script(
    bash: str, script: str, args: list[str]
) -> subprocess.CompletedProcess[str]:
    """Run supplied shell text with explicit positional arguments.

    Parameters
    ----------
    bash : str
        Bash executable.
    script : str
        Script text, optionally preceded by command replacements.
    args : list[str]
        Arguments exposed to the script.

    Returns
    -------
    subprocess.CompletedProcess[str]
        Captured status and output.
    """
    return subprocess.run(
        [bash, "--noprofile", "--norc", "-s", "--", *args],
        input=script,
        capture_output=True,
        text=True,
        encoding="utf-8",
        check=False,
    )


@pytest.mark.parametrize(
    "version,mode",
    [
        ("4.5.4", "ok"),
        ("4.6.0", "ok"),
        ("4.7.0", "foreign-config"),
        ("4.6.0", "configure-failure"),
        ("4.6.0", "build-failure"),
        ("4.6.0", "runtime-failure"),
        ("4.6.0", "version-mismatch"),
    ],
)
def test_opencv_smoke(bash: str, tmp_path: Path, version: str, mode: str) -> None:
    """Accept apt versions while rejecting configuration, link and runtime failures.

    Parameters
    ----------
    bash:
        Bash executable.
    tmp_path:
        Isolated probe directory.
    version:
        Version reported by CMake.
    mode:
        Simulated OpenCV integration outcome.
    """
    smoke = (ROOT / "src/_tests/smoke-base.sh").read_text(encoding="utf-8")
    section = smoke.split('    header "OpenCV — C++', 1)[1]
    section = (
        '    header "OpenCV — C++' + section.split('    header "Mirror policy', 1)[0]
    )
    preamble = r"""
export TMPDIR="$1"; mode="$2"; version="$3"; shift 3
failures=0
header() { :; }
ok() { echo "$1"; }
fail() { echo "$1"; failures=$((failures + 1)); }
dpkg-query() {
    [[ "$mode" != foreign-config ]] || return 1
    printf 'libopencv-dev:amd64: %s\n' "$2"
}
cmake() {
    if [[ "$1" == --build ]]; then
        [[ "$mode" != build-failure ]] || return 1
        printf '#!/bin/bash\nprintf "%%s\\n" "%s"\nexit %s\n' \
            "$([[ "$mode" == version-mismatch ]] && echo 0.0.0 || echo "$version")" \
            "$([[ "$mode" == runtime-failure ]] && echo 1 || echo 0)" \
            > "$2/opencv_probe"
        chmod +x "$2/opencv_probe"
    else
        [[ "$mode" != configure-failure ]] || return 1
        mkdir -p "$4"
        printf -- '-- OPENCV_VERSION=%s\n' "$version"
        echo '-- OPENCV_CONFIG=/usr/lib/cmake/opencv4/OpenCVConfig.cmake'
    fi
}
probe_main() {
"""
    result = run_script(
        bash,
        preamble + section + '\n}\nprobe_main\nexit "$failures"\n',
        [tmp_path.as_posix(), mode, version],
    )
    assert result.returncode == (0 if mode == "ok" else 1), result.stderr
    if mode == "ok":
        assert f"{version} (apt config, headers and runtime agree)" in result.stdout
    else:
        assert "apt config, headers and runtime agree" not in result.stdout


@pytest.mark.parametrize(
    "relative,option",
    [
        ("system/user.sh", "--groups"),
        ("system/ssh.sh", "--mode"),
        ("dev/precommit.sh", "--config"),
        ("integrations/ros2.sh", "--distro"),
        *(
            (f"libraries/{name}.sh", "--version")
            for name in ("cpptrace", "iceoryx", "libdatachannel", "rpclib")
        ),
    ],
)
def test_installer_arguments(bash: str, relative: str, option: str) -> None:
    """Reject malformed arguments before installation begins.

    Parameters
    ----------
    bash, relative, option : str
        Bash executable, installer path and a value-taking option.
    """
    script = (ROOT / "vendor/image-kit/scripts" / relative).read_text(encoding="utf-8")
    assert run_script(bash, script, ["--help"]).returncode == 0
    for args in (["--unknown"], [option], ["unexpected-positional"]):
        result = run_script(bash, script, args)
        assert result.returncode == 64, result.stderr


@pytest.mark.parametrize(
    "groups,expected", [("", 0), ("video", 64), ("video,,render", 64)]
)
def test_root_groups(bash: str, groups: str, expected: int) -> None:
    """Permit root reuse only without supplementary groups.

    Parameters
    ----------
    bash, groups : str
        Bash executable and requested group list.
    expected : int
        Expected exit status.
    """
    script = (ROOT / "vendor/image-kit/scripts/system/user.sh").read_text(
        encoding="utf-8"
    )
    result = run_script(bash, script, ["--username", "root", "--groups", groups])
    assert result.returncode == expected, result.stderr


@pytest.mark.parametrize("user", ["root", "luciole"])
@pytest.mark.parametrize("mode", ["disabled", "key-only", "password"])
def test_ssh_policy(bash: str, tmp_path: Path, user: str, mode: str) -> None:
    """Keep build-time and runtime SSH policy aligned for both account types.

    Parameters
    ----------
    bash, user, mode : str
        Bash executable, selected account and authentication mode.
    tmp_path : pathlib.Path
        Isolated configuration, key and password files.
    """
    # All privileged commands are inert. Only the generated config uses a real file.
    preamble = """
apt-get() { :; }; rm() { :; }; mkdir() { :; }; chmod() { :; }
chown() { :; }; touch() { :; }; ssh-keygen() { :; }
id() { if [ "$1" = -u ]; then echo 0; else echo root; fi; }
getent() { printf '%s:x:1000:1000::.:/bin/bash\n' "$2"; }
mock_sshd() { printf '%s\n' "$@"; }
chpasswd() { cat >/dev/null; }; export -f chpasswd
"""
    config = tmp_path / "sshd.conf"
    user_config = tmp_path / "sshd-user.conf"
    installer = (ROOT / "vendor/image-kit/scripts/system/ssh.sh").read_text(
        encoding="utf-8"
    )
    installer = installer.replace(
        "/etc/ssh/sshd_config.d/99-dev-image.conf", '"${TEST_CONFIG}"'
    ).replace("/etc/ssh/sshd_config.d/99-dev-image-user.conf", '"${TEST_USER_CONFIG}"')
    # Consume the test output paths before the real option parser sees its arguments.
    result = run_script(
        bash,
        preamble + '\nTEST_CONFIG="$1"; TEST_USER_CONFIG="$2"; shift 2\n' + installer,
        [
            config.as_posix(),
            user_config.as_posix(),
            "--default-user",
            user,
            "--mode",
            mode,
        ],
    )
    assert result.returncode == 0, result.stderr
    permit = {"disabled": "no", "key-only": "prohibit-password", "password": "yes"}
    expected = permit[mode] if user == "root" else "no"
    settings = config.read_text(encoding="utf-8")
    assert f"PermitRootLogin {expected}\n" in settings
    assert "AllowUsers" not in settings
    assert user_config.read_text(encoding="utf-8") == f"AllowUsers {user}\n"

    key = tmp_path / "authorized_keys"
    key.write_text("test public key\n", encoding="utf-8")
    password = tmp_path / "password"
    password.write_text("test password\n", encoding="utf-8")
    entrypoint = (ROOT / "vendor/image-kit/assets/docker-entrypoint.sh").read_text(
        encoding="utf-8"
    )
    entrypoint = entrypoint.replace("/usr/sbin/sshd", "mock_sshd")
    entrypoint = entrypoint.replace(
        "/etc/ssh/sshd_config.d/99-dev-image-user.conf", '"${TEST_USER_CONFIG}"'
    )
    entrypoint = entrypoint.replace(
        '"${USER_HOME}/.ssh/authorized_keys"', '"${TEST_KEY}"'
    )
    setup = (
        '\nDEFAULT_USER="$1"; SSH_MODE="$2"; TEST_KEY="$3"; SSH_PASSWORD_FILE="$4"\n'
        'TEST_USER_CONFIG="$5"; shift 5; unset BASH_ENV\n'
    )
    args = [
        user,
        mode,
        key.as_posix(),
        password.as_posix(),
        user_config.as_posix(),
        "echo",
        "command-executed",
    ]
    result = run_script(bash, preamble + setup + entrypoint, args)
    assert result.returncode == 0, result.stderr
    assert "command-executed" in result.stdout
    if mode != "disabled":
        assert f"PermitRootLogin={expected}" in result.stdout
        assert "AllowUsers=" not in result.stdout

    if user == "root" and mode == "password":
        result = run_script(
            bash,
            preamble + setup + entrypoint,
            [*args[:3], "", *args[4:]],
        )
        assert result.returncode == 64
        assert "requires SSH_PASSWORD_FILE" in result.stderr
        assert "command-executed" not in result.stdout

    if mode == "key-only":
        new_user = "luciole" if user == "root" else "root"
        result = run_script(bash, preamble + setup + entrypoint, [new_user, *args[1:]])
        assert result.returncode == 0, result.stderr
        assert "AllowUsers=" not in result.stdout
        assert user_config.read_text(encoding="utf-8") == f"AllowUsers {new_user}\n"
        key.write_text("", encoding="utf-8")
        for key_exists in (True, False):
            if not key_exists:
                key.unlink()
            result = run_script(bash, preamble + setup + entrypoint, args)
            assert result.returncode == 0, result.stderr
            assert "SSH awaits a public key" in result.stderr
            assert "command-executed" in result.stdout
            assert "PasswordAuthentication=no" in result.stdout
            assert "KbdInteractiveAuthentication=no" in result.stdout
            assert key.exists() == key_exists


@pytest.mark.parametrize("groups", ["", "video,render"])
def test_user_groups(bash: str, tmp_path: Path, groups: str) -> None:
    """Forward optional supplementary groups to account creation.

    Parameters
    ----------
    bash, groups : str
        Bash executable and supplementary group list.
    tmp_path : pathlib.Path
        Isolated sudoers output.
    """
    preamble = """
getent() { return 1; }; groupadd() { :; }; passwd() { :; }
apt-get() { :; }; rm() { :; }; mkdir() { :; }; chmod() { :; }; chown() { :; }
useradd() { printf '%s\n' "$@"; }
TEST_SUDOERS="$1"; shift
"""
    script = (ROOT / "vendor/image-kit/scripts/system/user.sh").read_text(
        encoding="utf-8"
    )
    script = script.replace('/etc/sudoers.d/"${USERNAME_VAL}"', '"${TEST_SUDOERS}"')
    result = run_script(
        bash,
        preamble + script,
        [
            (tmp_path / "sudoers").as_posix(),
            "--username",
            "luciole",
            "--groups",
            groups,
        ],
    )
    assert result.returncode == 0, result.stderr
    if groups:
        assert f"--groups\n{groups}\n" in result.stdout
    else:
        assert "--groups" not in result.stdout


def test_local_extensions(bash: str, tmp_path: Path) -> None:
    """Exercise local apt additions and delegation to the shared CUDA installer.

    Parameters
    ----------
    bash : str
        Bash executable.
    tmp_path : pathlib.Path
        Isolated installer and requirements files.
    """
    apt = (ROOT / "src/_scripts/dev/luciole-dev-tools.sh").read_text(encoding="utf-8")
    for args, expected in [(["--help"], 0), (["--unknown"], 64), (["unexpected"], 64)]:
        assert run_script(bash, apt, args).returncode == expected
    result = run_script(
        bash, 'apt-get() { printf "%s\\n" "$@"; }; rm() { :; }\n' + apt, []
    )
    assert result.returncode == 0, result.stderr
    assert "landscape-common\n" in result.stdout
    assert "sudo" not in result.stdout
    assert "gosu" not in result.stdout

    requirements = tmp_path / "requirements.txt"
    requirements.write_text("example-package\n", encoding="utf-8")
    common = tmp_path / "cuda-pip-packages.sh"
    common.write_text(
        (ROOT / "vendor/image-kit/scripts/python/cuda-pip-packages.sh").read_text(
            encoding="utf-8"
        ),
        encoding="utf-8",
        newline="\n",
    )
    common.chmod(0o755)
    wrapper = (ROOT / "src/_scripts/python/luciole-cuda-pip-packages.sh").read_text(
        encoding="utf-8"
    )
    for args in ([], ["--requirements"], ["--requirements", "missing"], ["--unknown"]):
        assert run_script(bash, wrapper, args).returncode == 64
    preamble = """
python3() { printf '%s\\n' "$@"; }; export -f python3
TEST_INSTALLER_DIR="$1"; shift
dirname() { printf '%s' "${TEST_INSTALLER_DIR}"; }
"""
    result = run_script(
        bash,
        preamble + wrapper,
        [tmp_path.as_posix(), "--requirements", requirements.as_posix()],
    )
    assert result.returncode == 0, result.stderr
    assert "--upgrade\npip\n" in result.stdout
    assert "--ignore-installed\npsutil\n" in result.stdout
    assert f"--requirement\n{requirements.as_posix()}\n" in result.stdout


def test_ascend_atc_onnx_shebang_isolation(tmp_path: Path) -> None:
    """Ensure ascend-atc patches /opt/onnx console script shebangs with -E safely.

    Parameters
    ----------
    tmp_path : pathlib.Path
        Isolated fake ``/opt/onnx/bin`` directory.
    """
    dockerfile = (ROOT / "src/ascend-atc/Dockerfile").read_text(encoding="utf-8")
    snippet = dockerfile.split("&& /opt/onnx/bin/python - <<'PY'\n", 1)[1].split(
        "\nPY\n", 1
    )[0]
    (tmp_path / "msprobe").write_bytes(b"#!/opt/onnx/bin/python\nimport sys\n")
    (tmp_path / "onnxsim").write_bytes(b"#!/opt/onnx/bin/python3.11\nimport sys\n")
    (tmp_path / "already").write_bytes(b"#!/opt/onnx/bin/python -E\nimport sys\n")
    (tmp_path / "activate").write_bytes(b"#!/bin/sh\necho hi\n")
    (tmp_path / "binary").write_bytes(b"\x7fELF\x00\x01\x02\nrest")

    exec(
        snippet.replace('Path("/opt/onnx/bin")', f'Path("{tmp_path.as_posix()}")'),
        {},
    )

    assert (tmp_path / "msprobe").read_bytes() == (
        b"#!/opt/onnx/bin/python -E\nimport sys\n"
    )
    assert (tmp_path / "onnxsim").read_bytes() == (
        b"#!/opt/onnx/bin/python3.11 -E\nimport sys\n"
    )
    assert (tmp_path / "already").read_bytes() == (
        b"#!/opt/onnx/bin/python -E\nimport sys\n"
    )
    assert (tmp_path / "activate").read_bytes() == b"#!/bin/sh\necho hi\n"
    assert (tmp_path / "binary").read_bytes() == b"\x7fELF\x00\x01\x02\nrest"
