# terraform-patterns

One Terraform / OpenTofu pattern at a time: latest features, lifecycle rules,
drift handling, and module design — each with working code and a short
"when to use / when not to" note.

## Patterns
- [x] `patterns/drift-detection/` — scheduled `plan -refresh-only` in CI,
      alerting on drift instead of discovering it during an apply
- [x] `patterns/lifecycle-rules/` — `ignore_changes`, `prevent_destroy`,
      `create_before_destroy`, `replace_triggered_by`, and their traps
- [x] `patterns/import-and-removed/` — adopting existing infra with
      `import` blocks, retiring resources with `removed` blocks
- [x] `patterns/terraform-test/` — native module tests with mock providers
- [x] `patterns/ephemeral-values/` — secrets that never land in state
- [x] `patterns/check-blocks/` — warn vs block: check blocks,
      preconditions and variable validation, and which job each does
- [x] `patterns/moved-blocks/` — rename or relocate resources
      without destroy/recreate, and when it's safe to delete the block
- [x] `patterns/module-inputs/` — object inputs with `optional()`
      defaults, `nullable = false`, and validation at the boundary
- [x] `patterns/destroy-false/` — `lifecycle { destroy = false }`:
      forget instead of delete, and where Terraform and OpenTofu
      remember that differently
