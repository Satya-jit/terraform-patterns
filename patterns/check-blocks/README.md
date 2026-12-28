# Check blocks: warn, don't block

**Analogy:** a car dashboard. Variable validation is the ignition
refusing to turn because there's no key. A precondition is the
handbrake — you are not moving until it's released. A check block is
the amber light: something deserves a look, and the car still drives,
because sometimes you know exactly why it's on and the meeting is in
ten minutes.

Terraform gives you all three, and picking the wrong one is a real
failure mode. Make everything a hard error and people start routing
around your module. Make everything a warning and the one rule that
mattered scrolls past in CI output nobody reads.

## The code

`main.tf` is a backup bucket, stood in for by `terraform_data` so it
runs with no cloud account. Retention comes from a variable or a
per-environment default, and each mechanism guards a different thing:

- Variable validation checks shape: positive, or null for the default.
  It can't see other inputs, so it doesn't pretend to judge whether
  the number suits the environment.
- A `precondition` on the resource checks the effective value: prod
  keeps at least 7 days. Three days of prod backups is a restore
  incident waiting for a long weekend, so this one blocks.
- Two `check` blocks watch relationships: retention over 90 days
  (typo, or compliance — Terraform can't know), and prod quietly
  dropping below the staging default because someone edited the
  defaults map.

```sh
terraform init
terraform plan -var retention_days=3     # fails: precondition
terraform plan -var retention_days=180   # warns, plans fine
terraform test
```

Check blocks landed in Terraform 1.5 and OpenTofu 1.6, hence the
`>= 1.6` floor — the one number that covers both.

## Details that matter

- **Check blocks run at the end, and can't stop anything.** Assertions
  evaluate after plan and after apply, and a failure is a warning in
  the output. That's the point, but it also means a check block is
  useless as a gate in CI unless something greps for the warning.
  If it must block, it's a precondition.
- **They can see what validation can't.** A check assertion can
  reference locals, resources, data sources, outputs — the whole
  graph. "The bucket we just created has versioning on" or "the
  endpoint answers" (a data source read inside the check) are the
  jobs it was built for: verifying the world matches the intent,
  after the fact.
- **Scoped data sources are the sharp edge.** A `data` block inside a
  check runs even when nothing else changed, on every plan. Point one
  at a slow or flaky endpoint and every plan inherits that flakiness.
  Keep check data sources cheap, or accept the noise knowingly.
- **Warnings need an owner.** A check warning that fires on every run
  for a month is wallpaper. Either the threshold is wrong, the config
  is wrong, or the check should be deleted. Treat a persistent warning
  like a flaky test: fix it or remove it, don't learn to ignore it.
- **In `terraform test`, a failed check is an error.** The same
  assertion that's a warning in plan fails a test run unless it's
  listed in `expect_failures` as `check.<name>`. That's a gift: the
  tests pin that the warning exists and fires for the right inputs,
  so deleting or weakening a check breaks CI instead of quietly
  removing the amber light.

## When to use / when not to

Use a check block for "this is probably wrong, but a human might know
better": cost smells, drift between related settings, post-apply
health assertions. Use a precondition for "this must never exist" and
variable validation for "this input is malformed".

Don't use check blocks as a substitute for policy tooling. If the
rule is "no public buckets, ever, across every team", that belongs in
OPA/Sentinel or an org policy where the team writing the module can't
edit it away. A check block is the module author talking to the module
user; policy is the platform talking to everyone.

**Production trade-off:** warnings preserve judgement calls, at the
cost of depending on someone reading plan output. In a pipeline where
plans auto-apply on merge, a warning nobody sees is no warning at
all — so the honest version of this pattern pairs check blocks with
a CI step that surfaces them on the PR, or accepts they're only for
the person running plan by hand.
