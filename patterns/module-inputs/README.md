# module inputs: the type is the contract

**Analogy:** a form with the optional boxes already filled in with
sensible answers, in pencil. You can rub one out and write your own,
but you don't have to fill in every box just to submit the form —
and the form tells you up front which boxes are actually required.

## What's here

A small `backup-bucket` module whose single input is an object type:

- `name` — required. No default, no `optional()`, so a call without
  it doesn't plan.
- `retention_days`, `versioning`, `labels` — `optional(type, default)`.
  Omitted or explicitly `null`, they land on the default.
- `lifecycle` — a nested object, defaulting as a whole to `{}`, with
  its own inner default for `abort_incomplete_multipart_days`.
- `nullable = false` on the variable itself, so `bucket = null` is
  rejected at the boundary instead of exploding inside the module.
- Two `validation` blocks for shape: bucket name format, retention
  within 1–365.

The root config calls it three ways — name only, everything
overridden, and retention passed as `null` — and outputs the
effective settings each time, so the defaults are visible in the
plan instead of being something you trust.

```bash
terraform init
terraform plan
terraform test
```

## Decisions that matter

**Defaults in the type, not in locals.** The older pattern is
`type = any` plus `lookup(var.bucket, "retention_days", 35)` scattered
through locals. Those defaults are invisible to callers, invisible
in docs, and every use site has to remember them. `optional()` puts
the default in the contract, once, where a reviewer changing it has
to argue for the change in the module's interface — and the tests
here pin the current values, so changing one is a deliberate diff.

**A variable default doesn't merge.** If `bucket` had a whole-object
`default`, a caller passing a partial object would replace it
entirely, not merge with it. Per-attribute defaults only exist
inside the type, via `optional()`. This is the trap that makes
people write the lookup() pile in the first place.

**Null is a value, and it beats absence.** By default variables are
nullable, so an explicit `null` overrides a default rather than
falling back to it. Two different defences for two different spots:
`optional(type, default)` makes a null *attribute* land on the
default, and `nullable = false` stops a null *object* at the door.
Note the asymmetry with `nullable = false` plus a default: then null
silently becomes the default. Here there's no default, so null is
an error. Pick per variable, on purpose.

**Shape in validation, policy elsewhere.** Name format and retention
bounds are properties of the input, so they fail at the boundary
with the input named in the error. "Prod needs at least 7 days" is
policy about how the module is used — that's a precondition or a
check block, as in `patterns/check-blocks/`. Mixing the two is how
validation blocks turn into a second copy of the module logic.

**Extra attributes are silently dropped.** Object type conversion
discards attributes the type doesn't declare, so a caller typo like
`retension_days = 90` plans cleanly and does nothing. There's no
strict mode for this. The defence is boring: outputs that show the
effective settings (as here), so a reviewer can see retention stayed
at 35 when the PR claimed 90.

## When to use / when not to

Use an object input when the settings only make sense together —
one bucket, one service, one node pool — and most callers want most
defaults. Don't use it to bundle unrelated knobs into one mega-object
just to shorten the variable list; that couples callers who only
share one setting. And a single required string doesn't need an
object around it. The contract should be as small as the decisions
it actually contains.

## Production trade-off

Every default in the type is a promise. Changing `retention_days`
from 35 to 14 in a module release silently changes every caller who
didn't set it — that's a breaking change wearing a one-line diff.
Defaults deserve the same changelog discipline as removed variables,
and the tests pinning them are what force that conversation. The
payoff is real though: callers state only the decisions they made,
and a plan diff shows intent instead of boilerplate.

Tested: `terraform fmt`, `validate` and `terraform test` (5 runs:
defaults filled, overrides kept, null attribute defaulted, bad name
and silly retention rejected) on Terraform 1.17.3, and the same
5 runs on OpenTofu 1.13.13. Not tested against a real bucket —
`terraform_data` stands in, so what's proven is the input contract,
not any provider behaviour.
