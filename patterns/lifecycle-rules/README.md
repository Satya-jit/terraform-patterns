# Pattern: lifecycle rules

**Analogy:** `lifecycle` is the house-rules page in a tenancy agreement.
Terraform's default contract is "make reality match the config, destroy
before recreating" — fine until an autoscaler also lives in the house,
the furniture is a production database, or moving out before moving in
means downtime. Each rule renegotiates one clause.

**Code:** `main.tf` runs offline with only the built-in
`terraform_data` resource — apply it, then follow the four experiments
in the header comment. The cloud shapes each rule is really for:

```hcl
# Autoscaler owns the count; Terraform owns everything else.
resource "aws_autoscaling_group" "app" {
  # ...
  lifecycle { ignore_changes = [desired_capacity] }
}

# GKE node pool with cluster autoscaling: same shape.
resource "google_container_node_pool" "app" {
  # ...
  lifecycle { ignore_changes = [node_count] }
}
```

**The four rules, and their traps:**

1. **`ignore_changes`** — after creation, stop comparing the listed
   attributes. Use when another controller legitimately owns a field
   (autoscaler counts, tags a policy engine stamps). Traps: the ignored
   attribute also disappears from drift detection (see
   `../drift-detection/` — you have told Terraform not to look), and
   `ignore_changes = all` turns Terraform into create-and-forget.
   Always name attributes; if the list keeps growing, the resource
   probably belongs to the other controller entirely.
2. **`prevent_destroy`** — any plan that would destroy the resource,
   including a forced replacement, fails. Use on databases, buckets,
   KMS keys. Traps: protection exists only while the block remains in
   config — deleting the whole resource block deletes the guard too,
   which is exactly the refactor where accidents happen. It is a
   seatbelt, not a lock; pair it with provider-level deletion
   protection and backups.
3. **`create_before_destroy`** — build the replacement before removing
   the original. Use for launch templates, certificates, anything
   where a gap means downtime. Traps: both generations must coexist,
   so fixed names collide (use `name_prefix`) and quota must fit
   double; the setting propagates to dependents, so one flip can
   cascade replacement order across a graph.
4. **`replace_triggered_by`** (Terraform 1.2+) — replace this resource
   when a referenced resource or attribute changes, even if its own
   arguments did not. Use when a new AMI / launch-template version /
   config bundle must roll the fleet. Trap: only managed resources can
   be referenced, not variables or data sources — `terraform_data` is
   the adapter that turns a value into a referenceable resource.

One rule about the rules: lifecycle arguments are evaluated before
expressions, so they accept literals and references only.
`prevent_destroy = var.is_prod` is an error by design — if prod and
dev need different guards, that difference belongs in separate modules
or roots, not a variable.

**When to use:** when a named external actor, a data-loss risk, a
zero-gap replacement, or a cross-resource trigger is real and you can
say which one in the commit message. **When not to:** as a reflex to
make a noisy plan quiet. Every lifecycle rule is Terraform agreeing
not to tell you something; a plan you silenced without understanding
is drift you chose.

**Production trade-off:** these four lines are the cheapest insurance
in Terraform and the most expensive blind spots. The discipline that
makes them net-positive is review: lifecycle diffs get the same
scrutiny as IAM diffs, each one carries a comment naming the actor or
risk it exists for, and `ignore_changes` lists get re-audited when the
other controller goes away.
