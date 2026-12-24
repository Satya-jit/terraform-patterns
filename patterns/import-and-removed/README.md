# Import and removed blocks: adoption and release, in code review

**Analogy:** taking over a house someone else built. The old way was
walking in with a clipboard (`terraform import` on a laptop, against
prod state, hoping you typed the right ID). The new way is filing the
paperwork first: the `import` block says "this existing thing becomes
ours", the plan shows exactly what would change, and a reviewer sees it
before anyone touches state. `removed` is the same paperwork in reverse —
handing the keys back without demolishing the house.

## The two blocks

Adopting (Terraform 1.5+, OpenTofu 1.6+; `for_each` over many imports
from 1.7):

```hcl
import {
  to = google_storage_bucket.uploads
  id = "app-uploads-prod"
}

resource "google_storage_bucket" "uploads" {
  name     = "app-uploads-prod"
  location = "ASIA-SOUTH1"
  # ...whatever the real bucket actually has
}
```

Releasing (1.7+ on both). Delete the resource block, add this instead:

```hcl
removed {
  from = google_storage_bucket.uploads
  lifecycle {
    destroy = false # forget it, don't delete it
  }
}
```

`main.tf` in this folder rehearses the whole cycle against
`terraform_data`, so it runs offline with no provider. The one rule that
matters in the rehearsal and in prod: **the import plan should be
boring.** "1 to import, 0 to change, 0 to destroy" means your config
describes reality. Anything else is a config bug to fix before apply,
because apply will happily "fix" the real bucket to match your wrong
config in the same run that adopts it.

## Traps I've actually seen

- **`destroy = false` is not the default.** Leave the `lifecycle` block
  out of `removed` and Terraform destroys the object — same as deleting
  the resource block, just with extra steps. Write it out every time,
  and read the plan line that says it won't be destroyed.
- **Generated config is a first draft, not the answer.**
  `terraform plan -generate-config-out=generated.tf` dumps every
  attribute including provider defaults and hardcoded literals where
  references belong. Useful for discovery, embarrassing to commit as-is.
  Trim until the plan is empty, then trim a bit more.
- **Import blocks are scaffolding.** Once applied, delete them. A repo
  full of stale import blocks makes the next adoption harder to review,
  and re-running one against an already-managed resource is noise at
  best. Same for `removed` after its apply lands.
- **`removed` can't pick one instance.** The `from` address takes no
  instance keys, so releasing `thing.pool["eu"]` alone isn't expressible
  — it's the whole resource or a manual `state rm`. Know that before you
  promise a partial handover.
- **Cross-config handovers take two applies.** Old config: `removed`
  with `destroy = false`, apply. New config: `import` with the same ID,
  apply. In between, nothing manages the resource, so do both in one
  sitting and don't let a scheduled drift check "help" in the gap.

## When to use / when not to

Use blocks whenever the change should be reviewed: adopting click-ops
infra into a team repo, splitting one state file into several, handing a
resource to another team. That's most of the time, now that they exist.

The CLI commands (`terraform import`, `terraform state rm`) still earn
their place for genuine one-offs and recovery work — a corrupted state
entry at 03:00 is not the moment for a PR. Just know the trade: nothing
in git records what you did, so write it in the incident notes instead.

**Production trade-off:** blocks make state changes reviewable and
repeatable across environments (the same import block works in staging
and prod, with per-env IDs), at the cost of two applies and a cleanup
commit for what used to be one command. For anything stateful, that
review is worth far more than the command was.

Tested with OpenTofu 1.10: `fmt -check`, `init`, `validate`, the
apply → `state rm` → import → plan cycle from `main.tf` (with the
`terraform_data` output-recompute diff noted there), and a `removed`
plan confirming the "will not be managed anymore" warning with no
destroy. Not tested against a real cloud
provider; the `id` format is the part that varies per resource, and
that's what the provider's import docs are for.
