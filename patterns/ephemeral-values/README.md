# Ephemeral values and write-only arguments

**Analogy:** a hotel key card programmed at the front desk. The desk
hands it over, the lock accepts it, and nobody writes the code in the
guest register. If the register leaks, there's nothing in it worth
stealing. Compare that with the old way: the code written in the
register, with a sticky note saying "please don't look at this page".

That sticky note is `sensitive = true`. It hides a value from
terminal output, but the value still sits in state and saved plans in
plain text, readable by anyone with access to either file. Ephemeral
values are the key card. They exist in memory for one run, get handed
to something that can use them, and are never written to state or a
plan file at all.

## The code

`main.tf` puts two secrets into a Kubernetes Secret, from two
different sources. The password is generated per run by an ephemeral
`random_password`. The API token was issued somewhere else, so it
comes in through a variable marked `ephemeral = true`. Both land in
`data_wo`, the write-only argument on `kubernetes_secret_v1` (added
in provider 2.36.0), paired with `data_wo_revision`.

Run the checks without a cluster:

```sh
terraform init
terraform validate
terraform test   # kubernetes is mocked, random really generates
```

A real apply needs a cluster and the token, supplied per run:

```sh
TF_VAR_api_token=... terraform apply
```

Versions matter here, and the two tools don't line up. Terraform got
ephemeral variables, outputs and resources in 1.10, then write-only
arguments in 1.11. OpenTofu shipped both together in 1.11. Since this
pattern needs the write-only half, `required_version = ">= 1.11"`
covers both. Provider support is per resource, not per provider: the
ephemeral `random_password` needs random 3.7+, and plenty of
resources still have no `_wo` argument at all.

## Details that matter

- **Ephemeral values only flow into ephemeral places.** Locals,
  ephemeral variables, ephemeral child-module outputs, other
  ephemeral blocks, provider config, provisioner/connection blocks,
  and write-only arguments. Anything else is a validation error —
  try feeding the password to a root output or a normal resource
  argument and Terraform refuses, because either would persist it.
  Root outputs can't be ephemeral at all, which is why this example
  only outputs the Secret's name and revision.
- **The revision is the rotation lever.** Terraform can't diff a
  value it never stored, so changing `api_token` alone plans clean
  and changes nothing. Bump `secret_revision` and the provider sends
  the current values again — a freshly generated password plus
  whatever token you passed in. Most resources name this
  `*_wo_version`; the kubernetes provider calls it
  `data_wo_revision`. Same idea, check the registry docs.
- **A generated password is only useful if it's written somewhere in
  the same run.** Every plan and apply generates a new one. If the
  revision hasn't moved, that new password is discarded and the
  Secret keeps the old one. That's correct behaviour, but it means
  the live password is whichever value the last revision bump wrote,
  and Terraform has no copy of it. The Secret is the record now.
- **Saved plans don't carry ephemeral values.** Plan in CI, apply
  later from the plan file, and you must supply `api_token` again at
  apply time. It can even be a different value. Pipelines that treat
  the plan file as a sealed artifact need a small rethink here.
- **Write-only arguments also accept plain values.** A literal string
  in `data_wo` works and stays out of state, but now the secret lives
  in git instead, which is worse. The write-only half only pays off
  when the source is ephemeral too.

## When to use / when not to

Use it wherever a resource offers a `_wo` argument for a secret you
currently pass through a sensitive variable: database passwords,
secret-manager versions, Kubernetes Secrets, key vault values. It's
also the right shape for short-lived provider credentials that only
need to exist during the run. Don't reach for it when the value has
to be read back by Terraform later, or when you need drift detection
on the secret itself — write-only values can't drift-check, by
construction. And if the resource has no write-only argument, the
pattern simply ends there. The fallback is the old one: sensitive
values in state, with state access treated as secret access.

## Production trade-off

The win is real: state and plan files stop being a copy of your
secrets, so a leaked state snapshot or a plan artifact in CI logs is
a smaller incident. But it solves less than the name suggests.
Everything else in state is still there — other resources' sensitive
attributes, endpoints, IDs — and old state versions and saved plans
from before the switch still hold the secret until they age out, so
rotating once after migrating is part of the job. The secret also
still exists at the destination: a Kubernetes Secret is base64 in
etcd unless you've turned on encryption at rest, and `data_wo`
doesn't change that. Rotation gets more manual, not less. There's no
diff to review, so the revision bump in the PR *is* the review, and
whoever bumps it owns making sure consumers pick up the new value.
Provider coverage is patchy enough that most real configs end up
mixed: some secrets write-only, some still in state, and the state
file needs protecting either way.

Tested with Terraform 1.17.3 and OpenTofu 1.13.12 (random 3.9.1,
kubernetes 3.6.0): `fmt -check`, `init`, `validate`, and
`terraform test` / `tofu test` — 2 runs pass on each, including an
assertion that `data_wo` reads back as null after apply. Not tested
against a real cluster, so the actual Secret write and revision
behaviour in the API server are from the provider docs, not from
running it.
