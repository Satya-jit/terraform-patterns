# Lifecycle rules, runnable with zero providers: every resource here is
# the built-in terraform_data, so `terraform init && terraform apply`
# works offline and each rule can be poked safely. The README maps each
# one onto the cloud resource where it actually earns its keep.
#
# Try, in order:
#   1. apply as-is
#   2. change var.image_tag      -> workload is replaced (rule 4)
#   3. change desired_count      -> plan shows nothing (rule 1)
#   4. terraform destroy         -> refused (rule 2)

terraform {
  # replace_triggered_by landed in Terraform 1.2; OpenTofu behaves the
  # same for all four rules used here.
  required_version = ">= 1.5"
}

variable "image_tag" {
  type    = string
  default = "v1.0.0"
}

variable "desired_count" {
  type    = number
  default = 3
}

# --- Rule 1: ignore_changes -------------------------------------------
# An autoscaler (or a human in the console) owns this number after
# creation. Without ignore_changes, every plan tries to revert it and
# Terraform fights the autoscaler forever. In real code this is
# aws_autoscaling_group.desired_capacity or a GKE node pool's
# node_count — ignore the specific attribute, never `all`.
resource "terraform_data" "autoscaled" {
  input = {
    desired_count = var.desired_count
  }

  lifecycle {
    ignore_changes = [input]
  }
}

# --- Rule 2: prevent_destroy ------------------------------------------
# The guard rail for stateful things: databases, buckets, KMS keys.
# Any plan that would destroy this — including a replacement — fails.
# Two traps: it only protects while the block stays in config (delete
# the resource block and the protection goes with it), and it takes a
# literal bool, so `prevent_destroy = var.is_prod` is an error.
resource "terraform_data" "stateful" {
  input = "pretend this is a production database"

  lifecycle {
    prevent_destroy = true
  }
}

# --- Rule 3: create_before_destroy ------------------------------------
# Replacement order flipped: build the new one, then remove the old.
# Only safe when both can exist at once, which in cloud APIs means a
# unique name per generation (name_prefix, never a fixed name) and
# quota for double. It also propagates: dependents of this resource
# inherit create-before-destroy, which can cascade surprisingly.
resource "terraform_data" "named" {
  input = {
    name = "app-${var.image_tag}" # unique per generation, like name_prefix
  }

  lifecycle {
    create_before_destroy = true
  }
}

# --- Rule 4: replace_triggered_by -------------------------------------
# Replace the workload when something *else* changes, even though its
# own arguments did not. References must be managed resources (not
# variables or data sources), so terraform_data acts as the adapter:
# bump var.image_tag and the release marker changes, which forces the
# workload to be replaced. Real shape: a launch template version or an
# AMI id triggering instance replacement.
resource "terraform_data" "release" {
  input = var.image_tag
}

resource "terraform_data" "workload" {
  input = "running ${var.image_tag}"

  lifecycle {
    replace_triggered_by = [terraform_data.release]
  }
}

output "workload" {
  value = terraform_data.workload.output
}
