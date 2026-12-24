# Adopting and releasing resources without the state surgery.
#
# Runnable with zero providers: terraform_data stands in for the bucket,
# cluster or database you'd really be adopting, so the whole dance can be
# rehearsed offline. The README maps it onto real cloud resources.
#
# Rehearse it in order:
#   1. tofu init && tofu apply          # "existing infra" appears
#   2. tofu state show terraform_data.uploads_bucket   # note the id
#      tofu state rm terraform_data.uploads_bucket     # now it's unmanaged
#   3. uncomment the import block below, paste that id in, tofu plan.
#      With a real resource the goal is "1 to import, 0 to change,
#      0 to destroy": any change means your config doesn't match reality
#      yet, and you fix the config, not the resource. terraform_data is
#      an imperfect stand-in here — nothing exists remotely to read the
#      input back from, so its plan shows the output being recomputed
#      ("1 to change"). That difference is itself the lesson: know which
#      diffs your resource type is supposed to show.
#   4. tofu apply, then delete the import block. It has done its job;
#      leaving it in is clutter that confuses the next reader.
#   5. For the reverse: delete the resource block, add the removed block
#      from the README, plan, and check the plan says the object "will
#      no longer be managed" but will NOT be destroyed.

terraform {
  # import blocks need Terraform 1.5+ (OpenTofu 1.6+), removed blocks
  # need 1.7+ on both. Pinning the floor here turns "works on my laptop"
  # into an error the whole team sees at init time.
  required_version = ">= 1.7"
}

variable "bucket_name" {
  type    = string
  default = "app-uploads-prod"
}

# The resource as it exists in the real world. In a real adoption this
# block is what you write to describe the thing that's already running —
# ideally starting from `plan -generate-config-out` output, then deleting
# the generated noise (every provider default gets dumped) until the
# plan is empty.
resource "terraform_data" "uploads_bucket" {
  input = {
    name = var.bucket_name
    # Pretend these came from the console: versioning was turned on by
    # hand in 2023 and nobody wrote it down. The import plan is how you
    # find out — it shows up as a diff you then encode here.
    versioning = true
  }
}

# Step 3 of the rehearsal: uncomment this.
#
# import {
#   to = terraform_data.uploads_bucket
#   # For terraform_data the id is a generated UUID. For a real resource it's
#   # whatever the provider's import docs say: a bucket name, a cluster
#   # location/name pair, a full resource path. Getting this wrong fails
#   # the plan, not the resource, which is the whole point.
#   id = "<the id from step 2>"
# }

output "uploads_bucket" {
  value = terraform_data.uploads_bucket.output
}
