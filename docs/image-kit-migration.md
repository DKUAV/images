# Image-Kit v2 Migration Notes

This repository migrated from an earlier dual-format adapter to `image-kit` 0.2, adopting the unified v2 manifest schema, dependency planner, and CLI. The legacy consumer-local CLI/repository adapters and `manifest-format` switch have been removed.

For the full engine specification, see the shared [v2 migration guide](../vendor/image-kit/docs/migration-v2.md) and [build architecture](build-architecture.md).

## What Changed

- **Unified schema and CLI:** `image-kit` 0.2 is the single source of truth for validation, planning, Bake rendering, smoke execution, and digest publication. `tools/images` remains only for compatibility imports and Luciole-specific repository checks (`tools/check_repository.py`).
- **Explicit variant channels:** YAML `name` is authoritative independently of directory names. Active references moved to explicit variant tags (`pytorch26.06-py3` for CUDA; stack-specific tags for Ascend).
- **Historical tags preserved:** Legacy global aliases (`latest`, `main`, bare SHA) are retained in the registry for existing consumers but are no longer updated.
- **Unchanged runtime behavior:** Software versions, installation order, SSH policies, default accounts, and smoke test assertions were preserved across the migration.

## Submodule Maintenance Rule

When making changes to `vendor/image-kit`, commit and publish the reviewed `image-kit` changes first, then update the submodule pin in this repository and run full CI validation. CI always checks out the pinned commit and never tracks a moving branch.
