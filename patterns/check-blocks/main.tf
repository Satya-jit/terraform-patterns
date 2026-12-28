# Three ways to say "this looks wrong", and only two of them stop you.
#
#   variable validation  - the input itself is malformed. Hard error,
#                          before anything is planned.
#   precondition         - this resource must not be created like this.
#                          Hard error, at plan/apply time.
#   check block          - the world doesn't look the way we expected.
#                          A warning. The apply still goes through.
#
# The example is a backup bucket. Retention under 7 days is a typo, not
# a choice, so it fails. Retention over 90 days is legal but expensive,
# so it warns. And a check block watches the effective setting after
# locals have had their say, which is the part variable validation
# can't see.
#
# Try it:
#   terraform init
#   terraform plan -var retention_days=3     # fails: precondition
#   terraform plan -var retention_days=180   # warns: check block
#   terraform test

terraform {
  # Check blocks landed in Terraform 1.5 and OpenTofu 1.6. Everything
  # else here (preconditions, terraform_data) is older than that.
  required_version = ">= 1.6"
}

variable "environment" {
  type        = string
  description = "Deployment environment."
  default     = "prod"

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment must be dev, staging or prod."
  }
}

variable "retention_days" {
  type        = number
  description = "How long backups are kept. Null means use the per-environment default."
  default     = null

  validation {
    # Shape only. Whether the number is sensible for this environment
    # is not the variable's business — it can't see the other inputs
    # it would need, and pretending otherwise is how validation blocks
    # turn into a second, worse copy of the module logic.
    # coalesce, not `== null || > 0`: Terraform evaluates both sides
    # of ||, and comparing null with > is an error, not false.
    condition     = coalesce(var.retention_days, 1) > 0
    error_message = "retention_days must be positive, or null for the default."
  }
}

locals {
  default_retention = {
    dev     = 7
    staging = 14
    prod    = 35
  }
  retention_days = coalesce(var.retention_days, local.default_retention[var.environment])
}

# Stands in for the real bucket. terraform_data is the built-in no-op
# resource, which keeps this pattern runnable with no cloud account —
# swap in google_storage_bucket and the lifecycle block stays as-is.
resource "terraform_data" "backup_bucket" {
  input = {
    environment    = var.environment
    retention_days = local.retention_days
  }

  lifecycle {
    precondition {
      # Hard floor, checked against the effective value. A prod bucket
      # keeping 3 days of backups is a restore incident waiting for a
      # long weekend, so this one blocks.
      condition     = var.environment != "prod" || local.retention_days >= 7
      error_message = "prod backups must be kept at least 7 days, got ${local.retention_days}."
    }
  }
}

check "retention_not_extravagant" {
  assert {
    # Soft ceiling. 180 days might be a compliance requirement or a
    # fat-fingered 18 — Terraform can't know, so it shouldn't decide.
    # The warning lands in plan and apply output where a reviewer
    # sees it, and the change still ships if it's deliberate.
    condition     = local.retention_days <= 90
    error_message = "retention is ${local.retention_days} days; over 90 usually means a typo or a compliance ask worth writing down."
  }
}

check "prod_not_on_dev_defaults" {
  assert {
    # This is the class check blocks exist for: a relationship between
    # values that no single variable owns. Prod silently inheriting a
    # short retention because someone edited the defaults map is
    # exactly the drift nobody notices in a diff.
    condition     = var.environment != "prod" || local.retention_days >= local.default_retention["staging"]
    error_message = "prod retention (${local.retention_days}d) is below the staging default; check the defaults map."
  }
}

output "retention_days" {
  description = "The retention that actually took effect, after defaults."
  value       = local.retention_days
}
