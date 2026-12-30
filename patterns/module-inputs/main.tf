# Calling the module twice: once saying almost nothing, once saying
# quite a lot. Both are complete calls. The difference between them
# is exactly the decisions each caller actually made — nothing is
# copied in just to satisfy the type.
#
# Try it:
#   terraform init
#   terraform plan    # read the outputs: defaults already filled in
#   terraform test

terraform {
  required_version = ">= 1.3"
}

module "minimal" {
  source = "./modules/backup-bucket"

  # Name only. Retention, versioning, labels and lifecycle all come
  # from the defaults in the module's type constraint.
  bucket = {
    name = "app-backups"
  }
}

module "explicit" {
  source = "./modules/backup-bucket"

  bucket = {
    name           = "db-backups"
    retention_days = 90
    versioning     = false
    labels = {
      team = "platform"
    }
    lifecycle = {
      abort_incomplete_multipart_days = 3
    }
  }
}

module "null_attribute" {
  source = "./modules/backup-bucket"

  # An explicit null on an optional attribute with a default is
  # treated as "not provided", not as a value. This is what lets a
  # caller pass through a variable that might be null without
  # wrapping every attribute in a conditional.
  bucket = {
    name           = "logs-backups"
    retention_days = null
  }
}

output "minimal" {
  description = "Effective settings when the caller only gave a name."
  value       = module.minimal.settings
}

output "explicit" {
  description = "Effective settings when the caller overrode everything."
  value       = module.explicit.settings
}

output "null_attribute" {
  description = "Effective settings when retention was passed as null."
  value       = module.null_attribute.settings
}
