# Build Architecture

This repository uses the commit-pinned `image-kit` 0.2 package (`vendor/image-kit`) as its build engine, owning schema v2 validation, dependency planning, native Buildx Bake rendering, smoke test execution, and digest-based publication.

- **YAML manifests (`src/<image>/image.yml`)** declare package identity (`name`), variants, platforms, build arguments, internal bases, copied inputs, and smoke test contracts. Directories only locate manifests and explicitly referenced files.
- **Dockerfiles** define installation order and direct-build defaults.
- **Consumer checks (`tools/`)** enforce Luciole-specific rules: `USERNAME` inheritance, Dockerfile `ARG`/`COPY` wiring, bilingual READMEs, and English-only `docs/`.
- **Generated artifacts** (plans, Bake files, digest summaries, and publication receipts) are CI artifacts and are not committed to Git.

For shared engine contracts, see the `image-kit` [manifest reference](../vendor/image-kit/docs/manifest-reference.md), [CLI reference](../vendor/image-kit/docs/cli-reference.md), and [v2 migration guide](../vendor/image-kit/docs/migration-v2.md).

## Target Selection and Native Execution

### Selection & Change Detection

- **Explicit selection:** `plan --all`, `--family <YAML-name>`, or `--target <name/variant>`.
- **Git-based selection:** `plan --base <sha> --head <sha>` tracks manifest, Dockerfile, installation, and smoke test inputs (including deleted and renamed paths) and propagates changes to downstream consumers.
  - README and Compose edits alone do not trigger image builds.
  - Tooling, schema, workflow, `.gitmodules`, and `vendor/image-kit` pin updates rebuild all targets.
- **Ancestor expansion:** Required internal parents are automatically added to the build graph on needed platforms without being selected for publication. A parent may support more platforms than its child. Internal bases (`base.target` + `base.context`) connect within the same checkout via Bake named contexts.

### Native Worker Matrix

No QEMU cross-compilation is configured. The planner derives one worker per independent dependency component and native platform, assigning each row a `component` identifier and unique `worker_id`:

- **CUDA component (`luciole-cuda-base`, `luciole-cuda-dev`, `luciole-cuda-runtime`)** runs together on native `linux/amd64` and `linux/arm64` workers.
- **Ascend TorchNPU component (`luciole-ascend`, `ascend-peft`, `ascend-torch-infer-server`)** runs on a native `linux/arm64` worker.
- **Ascend ATC component (`ascend-atc`)** runs on its own native `linux/arm64` worker.

Each worker retains the full plan, passes `--component` to engine commands, and runs `build-test` to validate the generated Bake graph before building and testing.

### Runner Disk & Cache Policy

Hosted runners free unused preinstalled SDKs and Docker images before creating Buildx (retaining Python, Node, and Docker), cap BuildKit solver parallelism to `1`, and report disk usage even on failure. Disk headroom must cover both the BuildKit cache and locally loaded smoke-test images.

- Load graphs import architecture-scoped GitHub Actions caches only; trusted publication jobs may export them.
- Direct shell builds expose Actions cache runtime variables through the pinned helper action.

## Smoke Testing

All smoke tests mount test files read-only, disable image pulls (`--pull=never`), and receive `SMOKE_HARD_GATE`:

- **CUDA images** keep the image's default entrypoint and user and source `src/_tests/_lib.sh`. `luciole-cuda-base` uses `policy: advisory` (assertion failures are logged without failing publication); `luciole-cuda-dev` and `luciole-cuda-runtime` use `policy: required`.
- **Ascend images** override the entrypoint with `bash`, restore the installed vendor CANN environment, and explicitly exercise the real Ascend entrypoint and SSH login modes (including key-only startup without a preconfigured `authorized_keys`).
- Container startup errors, missing scripts, and Docker execution failures are always fatal, regardless of advisory policy. Hardware NPU checks (`src/_tests/npu-ascend.sh`) run separately on compatible hosts.

## Publication and Formal Releases

### Pull Requests vs. Trusted Publication

- **Pull requests** run with `contents: read` only — they never log in to GHCR, push images, or export caches.
- **Main and manual publications** follow a four-stage verification flow:
  1. Build locally and pass native smoke tests.
  2. Push selected targets by immutable digest (`containerimage.digest`).
  3. Re-test the immutable published images with `test --metadata build-metadata.json`: validates all selected digests, pulls each image for the native platform, tags it under the local smoke reference (keeping unpublished ancestors local), and re-runs smoke tests. This guards against a second Bake solve producing untested layers.
  4. Collect digest metadata (`collect`): resolves each pushed digest's runnable platform manifest (excluding attestations) via `imagetools inspect` without pulling layers, and verifies that its `config.digest` matches the locally smoke-tested image's config ID.

Full Bake provenance is passed via files/stdin (encoded with `toJSON` inside a quoted Node heredoc), never through environment variables or command-line arguments. Build identity uses `<run-id>-<attempt>` consistently across all stages, and native digest artifacts include `worker_id` to prevent same-platform filename collisions.

### Tag Merging & Promotion

The merge job waits for all native workers, validates the complete original plan, verifies platform coverage and shared build identity, and preflights existing build tags before writing to the registry:

| Tag Type | Format | Rules |
| --- | --- | --- |
| Immutable build | `<variant>-<sha12>-<run-id>-<attempt>` | Written first; never overwritten with different content. |
| Variant channel | `<variant>` | Advances on `main` only after all build tags succeed. Other refs receive build tags only. |
| Formal release | `<variant>-vMAJOR.MINOR.PATCH` | Created by the separate release workflow from a verified `main` receipt (`publication.json`), without rebuilding. |

- No global `latest`, `main`, bare SHA, or unprefixed version tags are generated; historical artifacts remain intact.
- Publication receipts (`publication.json`) are attempt-qualified and retained for 90 days.
- Registry writes across tags are sequential rather than transactional; any failure halts subsequent promotion. Pin an index digest whenever strict reproducibility is required.
