# Renaming things without destroying them.
#
# Terraform matches config to state by address. Rename a resource, move
# it into a module, or change a for_each key, and as far as Terraform
# can tell one object was deleted and a different one appeared. The
# plan says destroy + create, and for a bucket or a database that plan
# is an outage with extra steps.
#
# A moved block records the old address beside the new shape:
#
#   moved {
#     from = <old address>
#     to   = <new address>
#   }
#
# This file is the "after" picture of two refactors at once:
#
#   1. terraform_data.backup_bucket moved into a module, because the
#      bucket grew opinions (retention, naming) that deserved a home.
#   2. terraform_data.retention_policy["prod-eu"] became ["eu"], when
#      the key convention changed from env-region to just region.
#
# Try it:
#   terraform init
#   terraform plan    # fresh state: moved blocks are a no-op
#   terraform test
#
# To see the move itself, apply the "before" config from the README
# into a scratch dir, copy its state here, and plan again. The plan
# should show both objects as moved, 0 to destroy.

terraform {
  # moved blocks landed in Terraform 1.1 (OpenTofu has them too).
  required_version = ">= 1.1"
}

module "backup_bucket" {
  source = "./modules/backup-bucket"

  environment    = "prod"
  retention_days = 35
}

moved {
  from = terraform_data.backup_bucket
  to   = module.backup_bucket.terraform_data.this
}

resource "terraform_data" "retention_policy" {
  for_each = toset(["eu", "us"])

  input = {
    region = each.key
  }
}

moved {
  # One moved block per renamed instance. Keys that didn't change
  # ("us") need nothing — only the address that moved gets a record.
  from = terraform_data.retention_policy["prod-eu"]
  to   = terraform_data.retention_policy["eu"]
}

output "bucket" {
  description = "The bucket settings, wherever the resource now lives."
  value       = module.backup_bucket.settings
}

output "policy_regions" {
  description = "Regions with a retention policy."
  value       = sort(keys(terraform_data.retention_policy))
}
