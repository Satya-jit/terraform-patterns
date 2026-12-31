# destroy = false: forget it, don't delete it. Runnable offline —
# terraform_data stands in for the bucket / database / DNS zone that
# must outlive the stack that created it.
#
# Try, in order:
#   1. terraform init && terraform apply
#   2. terraform plan -destroy
#        keep      -> "will no longer be managed, but will not be destroyed"
#        ephemeral -> destroyed as usual
#   3. Delete the terraform_data.keep block and plan again. This is
#      where the two tools split — see the README before you apply
#      anything. On Terraform that plan destroys keep; on OpenTofu
#      it forgets it.
#   4. Put the block back, apply, then plan with -var generation=v2:
#      a replacement forgets the old object and creates a new one.
#      Every bump leaves another orphan behind.

terraform {
  # No single constraint says what we mean. The resource-level
  # destroy argument needs Terraform >= 1.16 or OpenTofu >= 1.12,
  # and ">= 1.16" would reject OpenTofu 1.13 outright. So the floor
  # here is OpenTofu's, and Terraform 1.12-1.15 fails closed with
  # "Unsupported argument" instead of silently ignoring the rule.
  # Pin the actual tool version in CI, per tool.
  required_version = ">= 1.12"
}

variable "generation" {
  description = "Bump to force a replacement of the kept resource."
  type        = string
  default     = "v1"
}

# The thing that must survive teardown: in real code a bucket holding
# backups, a database, a DNS zone. destroy = false means any plan
# that would destroy this — terraform destroy, a replacement, the
# instance dropping out of a for_each — instead removes it from
# state and leaves the real object alone.
#
# Literal only, on both tools: destroy = var.keep is an error at
# plan time. (OpenTofu's validate lets it through; plan does not.
# Don't trust validate alone here.)
resource "terraform_data" "keep" {
  input            = "pretend this is a backup bucket"
  triggers_replace = var.generation

  lifecycle {
    destroy = false
  }
}

# Everything else in the stack tears down normally. The rule is
# per-resource, not a stack-wide "never delete anything" switch.
resource "terraform_data" "ephemeral" {
  input = "scratch space, safe to delete"
}

output "keep" {
  description = "The kept resource, still managed for now."
  value       = terraform_data.keep.output
}

output "ephemeral" {
  description = "The resource with no protection."
  value       = terraform_data.ephemeral.output
}
