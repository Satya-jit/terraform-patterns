# destroy = false: forget it, don't delete it

**Analogy:** handing back a company laptop versus shredding it.
`prevent_destroy` is the alarm that stops the shredding and makes a
human decide. `destroy = false` is quieter: take my name off the
register, leave the machine on the shelf. The object carries on
existing — it just stops being yours to manage.

## What's here

One `terraform_data` standing in for a backup bucket, with
`lifecycle { destroy = false }` on it, and one ordinary resource
next to it. The argument is new-ish: OpenTofu 1.12 (May 2026) first,
Terraform 1.16 (August 2026) after. Before that, `destroy = false`
only existed inside a `removed` block — see
`patterns/import-and-removed/`.

Any plan that would destroy the kept resource forgets it instead:
`terraform destroy`, a forced replacement, an instance dropping out
of a `for_each`. The plan says so in plain words — "will no longer
be managed by Terraform, but will not be destroyed" — and the
destroy count doesn't include it.

```bash
terraform init
terraform apply
terraform plan -destroy   # read the keep line, then the count
terraform test
```

## Decisions that matter

**Same syntax, different memory.** This is the part that will bite
someone who runs both tools. OpenTofu writes the setting into state
(`"skip_destroy": true` on the instance), so it survives the config:
delete the resource block and the plan still forgets. Terraform
doesn't record it, so deleting the block deletes the protection and
the plan destroys the object — the same hole `prevent_destroy` has
always had. If the handover is "delete this block", a `removed`
block is the reviewed, tool-independent way to say it. If the rule
is "teardown must never take the data with it", `destroy = false`
on the resource is the standing policy. They look interchangeable.
They aren't.

**It beats `prevent_destroy`, silently.** Set both and the destroy
plan doesn't error — it forgets. That's coherent (nothing is being
destroyed, so there's nothing to prevent) but it means stacking the
two "for safety" quietly downgrades an alarm into a shrug. Pick the
intent: stop and make a human look (`prevent_destroy`), or let
teardown proceed and keep the object (`destroy = false`).

**Replacement orphans accumulate.** Bump `generation` here and the
plan is "must be replaced, but the existing object will not be
destroyed": forget the old, create the new. With a real bucket that
has a fixed name, the create then fails because the forgotten
bucket still owns the name. With unique names it succeeds and
leaves an unmanaged copy behind, every time. Either way, someone
owns the cleanup list, and it isn't in state any more.

**Forgotten means invisible.** Once forgotten, the object is out of
drift detection, out of `plan`, out of every report built on state
— see `patterns/drift-detection/` for what that costs. Adding the
block back plans a create, not a reunion; getting it back under
management is an `import`. And the exit codes differ: Terraform's
`destroy` exits 0, OpenTofu's exits 1 because it "left behind
forgotten instances", unless you pass `-suppress-forget-errors`.
An ephemeral-environment pipeline that treats destroy as pass/fail
needs to know which behaviour it bought.

**Literal only, and the version floor is awkward.** `destroy =
var.keep` fails at plan on both tools (OpenTofu's `validate` waves
it through, so validate-only CI won't catch it). There's also no
`required_version` that means "Terraform ≥ 1.16 or OpenTofu ≥
1.12" — `>= 1.16` rejects OpenTofu 1.13. The code here floors at
1.12 and lets old Terraform fail closed on the unknown argument.
Pin the real version per tool in CI; the constraint can't say it.

## When to use / when not to

Use it when data must outlive the stack that created it: a bucket a
temporary environment writes backups into, a DNS zone, a KMS key
other things still reference. Don't use it as a general
"production is scary" blanket — a stack where nothing can be
destroyed is a stack nobody can clean up, and the orphans bill you
quietly. And don't reach for it when what you actually want is a
reviewed handover to another team or state file; that's `removed`
plus `import`, with both applies in one sitting.

## Production trade-off

`destroy = false` trades a loud failure for a quiet obligation.
Teardown stops being dangerous and starts being incomplete: every
forgotten object needs an owner, a name someone can find later, and
a deliberate decision to adopt or delete it. That's a good trade
for data you can't recreate. It's a bad one as a reflex, because
the plan output that used to force the conversation now just
mentions, in passing, that something will no longer be managed.

Tested on Terraform 1.17.3 and OpenTofu 1.13.13: `fmt -check`,
`validate`, `terraform test` / `tofu test` (2 runs), apply, then
`plan -destroy` (keep forgotten, ephemeral destroyed), a
replacement plan via `generation=v2`, and deleting the keep block
(Terraform plans a destroy, OpenTofu plans a forget — verified,
not assumed). Also verified: both guards together forget instead
of erroring, `destroy = var.keep` fails at plan on both, and
`tofu destroy` exits 1 where `terraform destroy` exits 0. Not
tested against a real bucket; `terraform_data` has no name to
collide and no bill, so the orphan costs above are reasoning, not
measurement.
