# A module input is a contract. This one says, in the type itself,
# what a caller must provide (a name), what they may provide
# (everything else), and what they get if they don't (the defaults
# written next to each optional attribute).
#
# The old way was a variable per knob, or worse, type = any and a
# pile of lookup() calls with defaults buried in locals. lookup
# defaults are invisible to the caller and untestable at the
# boundary. optional() puts the default in the contract, where
# `terraform plan` and the docs can both see it.

terraform {
  # optional() with defaults landed in Terraform 1.3 (OpenTofu has
  # it too). nullable is older than that.
  required_version = ">= 1.3"
}

variable "bucket" {
  description = "Backup bucket settings. Only the name is required; the rest default sensibly."
  type = object({
    name = string

    # optional(type, default): omitted or explicitly null both land
    # on the default, so inside the module these are never null.
    # That is the whole point — no coalesce() at every use site.
    retention_days = optional(number, 35)
    versioning     = optional(bool, true)
    labels         = optional(map(string), {})

    # Nested objects default the same way. The outer default ({})
    # means "no lifecycle opinion", and the inner one fills in the
    # number. Without the outer default, every caller would have
    # to pass lifecycle = {} just to say nothing.
    lifecycle = optional(object({
      abort_incomplete_multipart_days = optional(number, 7)
    }), {})
  })

  # Without this, a caller passing bucket = null hands the module a
  # null object and every attribute access below explodes with a
  # confusing error. nullable = false rejects it at the boundary,
  # in the caller's face, where the mistake actually is. Note the
  # asymmetry: there is no default here, so null is an error. With
  # a default, null would silently become the default instead.
  nullable = false

  validation {
    # Shape checks live on the variable: they fail before anything
    # is planned, and the error names the input, not a resource
    # three modules deep. Whether 35 days is *enough* for prod is
    # a policy question — that belongs in a precondition or check
    # block (see patterns/check-blocks/), not here.
    condition     = can(regex("^[a-z0-9][a-z0-9-]{1,61}[a-z0-9]$", var.bucket.name))
    error_message = "bucket.name must be a valid bucket name: lowercase letters, digits and hyphens, 3-63 characters."
  }

  validation {
    condition     = var.bucket.retention_days >= 1 && var.bucket.retention_days <= 365
    error_message = "bucket.retention_days must be between 1 and 365."
  }
}

# Stands in for the real bucket, same as the other patterns:
# terraform_data keeps this runnable with no cloud account. The
# input contract is the subject here, not the resource.
resource "terraform_data" "this" {
  input = {
    name           = var.bucket.name
    retention_days = var.bucket.retention_days
    versioning     = var.bucket.versioning
    labels         = var.bucket.labels
    lifecycle      = var.bucket.lifecycle
  }
}

output "settings" {
  description = "The effective settings after defaults, so callers can see what they actually got."
  value       = terraform_data.this.input
}
