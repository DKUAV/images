# Luciole Manifest Reference

This repository validates manifests directly against the packaged `image-kit` [v2 JSON schema](../vendor/image-kit/src/image_kit/schemas/image.schema.json) with no consumer-local schema copy. See the shared [field reference](../vendor/image-kit/docs/manifest-reference.md) for every schema property.

## Validation Commands

Run Luciole's policy check (which also validates the full `image-kit` schema v2 graph) from the repository root:

```bash
uv sync --locked --extra dev
source .venv/bin/activate
python -m tools.check_repository
# Or run schema-only validation:
# image-kit validate
```

## Luciole Manifest Conventions

### Identity & Variants

- `name` defines the published GHCR package (`ghcr.io/dkuav/<name>`) independently of its directory name.
- Every Luciole manifest currently declares one explicit variant:
  - **CUDA images:** `pytorch26.06-py3`
  - **Ascend images:** the vendor stack identifier (for example, `2.10.0.post7-cann9.2.0-910b-ubuntu22.04-py3.12`)
- Build arguments (`build_args`) and smoke tests (`tests`) are declared under each variant.

### Internal & External Bases

- **External bases** require an explicit version tag and an explicit `digest` value (a `sha256:...` digest or `null`).
- **Internal bases** reference another manifest variant via `base.target` and `base.context` (for example, `base.target: luciole-cuda-base/pytorch26.06-py3` with `base.context: internal_base`, or `ascend_base` / `ascend_peft` for Ascend derivatives).
- A parent's `platforms` must be a superset of every child's `platforms`.

### Consumer Policy Checks (`tools/check_repository.py`)

In addition to `image-kit` schema and graph validation, Luciole enforces:

- **Account consistency:** Child `USERNAME` build arguments must match their internal parent.
- **Dockerfile wiring:** Every variant `build_args` key (plus `BASE_IMAGE`) must be declared with `ARG` in the Dockerfile, and every non-`--from` `COPY` source must be an individual file (automatically extracted into change-detection `inputs` by `image-kit`; top-level `inputs` in `image.yml` is only needed for extra non-`COPY` files).
- **Documentation parity:** Root and per-image `README.md` / `README_zh.md` pairs must exist, cross-link each other, and have no broken local Markdown links; `docs/` must remain English-only.

### Smoke Test Contracts

- Smoke scripts live under `src/_tests/` and declare `library: src/_tests/_lib.sh` (automatically included in change detection); list any additional sourced helpers in `tests[].inputs`.
- CUDA tests use `entrypoint: image`; Ascend tests use `entrypoint: bash` to restore the CANN environment before testing the real entrypoint and SSH modes.
- `luciole-cuda-base` uses `policy: advisory`; all other images use `policy: required`.

## Common Local Workflows

Build and smoke-test a target on the current host architecture in one command:

```bash
image-kit build luciole-cuda-dev
# Preview without Docker: image-kit build luciole-cuda-dev --dry-run
```

Or run the underlying CI stages explicitly:

```bash
image-kit plan --target luciole-cuda-dev/pytorch26.06-py3 --output build-plan.json
revision=$(git rev-parse HEAD)
image-kit bake --plan build-plan.json --owner dkuav \
  --repository dkuav/images --revision "$revision" --platform linux/amd64 \
  --mode load --output docker-bake.load.json
image-kit build-test --plan build-plan.json --bake docker-bake.load.json \
  --owner dkuav --revision "$revision" --platform linux/amd64
```

See the shared [CLI and artifact reference](../vendor/image-kit/docs/cli-reference.md) for `collect`, `merge`, and `release` commands.
