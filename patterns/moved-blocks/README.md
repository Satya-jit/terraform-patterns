# moved blocks: rename it, don't recreate it

**Analogy:** changing the name on a locker. The contents don't move,
nobody empties it into the corridor — you update the label and the
register that maps names to lockers. Terraform's register is state,
and the address is the name. Rename the resource without telling
state, and Terraform thinks the old locker was emptied and a new one
rented. For a bucket or a database, "destroy and recreate" is not a
refactor, it's an incident.

## What's here

The "after" picture of two refactors, with a `moved` block for each:

- `terraform_data.backup_bucket` moved into
  `module.backup_bucket.terraform_data.this` — extracting a module.
- `terraform_data.retention_policy["prod-eu"]` became `["eu"]` — a
  `for_each` key rename. The `["us"]` instance didn't change, so it
  gets no block.

`terraform_data` stands in for the real bucket so this runs with no
cloud account. The addresses are the point, not the resource type.

## See the move happen

```bash
terraform init && terraform plan   # fresh state: moved blocks no-op
terraform test
```

For the real thing, apply the "before" config in a scratch directory:

```hcl
resource "terraform_data" "backup_bucket" {
  input = { environment = "prod", retention_days = 35 }
}

resource "terraform_data" "retention_policy" {
  for_each = toset(["prod-eu", "us"])
  input    = { region = each.key }
}
```

Copy that state file into this directory and plan again. You should
see both objects reported as moved and a plan of 0 to add, 0 to
destroy. (One in-place update: the `eu` policy's `region` input
changed with its key. That's a value change, not a move problem —
moved blocks preserve identity, they don't freeze attributes.)

Delete the copied state afterwards. State files don't belong in Git,
this repo included.

## Decisions that matter

**In code, not in a runbook.** The old way was `terraform state mv`
typed by whoever ran the apply, in the right order, in every
environment. Miss one environment and it destroys there. A `moved`
block travels with the code, shows up in review, and applies
everywhere the code does. `state mv` still exists for surgery; it
shouldn't be the migration plan.

**Same type only.** `from` and `to` must be the same kind of object —
a resource can't move into a different resource type or become a data
source. Changing type is a different problem (import the new, remove
the old; see `patterns/import-and-removed/`).

**Removing a moved block is a breaking change.** In a root config you
can delete it once every environment has applied past the move. In a
shared module, keep it: a caller upgrading from two versions ago still
has state at the old address, and without the block their upgrade
plans a destroy. When in doubt, leave it — a stale moved block costs
four lines, a missing one costs a bucket.

**Moves chain.** `a -> b` in one release and `b -> c` in the next
still works for state that's still at `a`. That's what makes the
"keep them in modules" advice above survivable instead of a pile of
contradictions.

## When to use / when not to

Use it for any address change you'd otherwise fear: renames, module
extractions, `count` to `for_each`, key renames. Don't reach for it
when the object itself should change — if the new shape means a
different bucket in a different region, that's a migration with data
copying, and pretending it's a rename just hides the work.

## Production trade-off

The plan is the proof, and it has to be read. A moved block with a
typo in `from` matches nothing, errors nowhere, and the destroy you
were avoiding is sitting right there in the plan output. So the
discipline is: refactor PRs get checked for "0 to destroy" before
merge, the same way drift plans get checked in
`patterns/drift-detection/`. The block makes the safe outcome
possible; reading the plan makes it actual.

Tested: `terraform fmt`, `validate`, `terraform test` (2 runs, fresh
state), and the before/after state experiment above against
Terraform 1.9.8 — both objects moved, 0 to destroy. Not tested
against a real cloud resource; `terraform_data` has no provider-side
identity to preserve, a real bucket does, which is exactly why the
plan check matters.
