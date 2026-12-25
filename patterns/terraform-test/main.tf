# A tiny naming module, small enough that the tests are the point.
#
# It builds a globally-unique-ish bucket name: service, environment and
# a random suffix, because bucket names live in one global namespace
# and "app-uploads-prod" was taken by somebody in 2019. The random_id
# is also what makes this a good test subject: it's a real provider
# resource with computed attributes, which is exactly the part that's
# awkward to assert on without mocking.

terraform {
  # mock_provider in the tests needs Terraform 1.7+. OpenTofu added
  # provider mocking in 1.8. Pinning the floor here turns "tests pass
  # on my machine" into an error everyone sees at init time.
  required_version = ">= 1.7"

  required_providers {
    random = {
      source  = "hashicorp/random"
      version = ">= 3.5"
    }
  }
}

variable "service" {
  type        = string
  description = "Service that owns the bucket, e.g. app-uploads."

  validation {
    # Bucket names are lowercase DNS-ish. Catching a bad service name
    # here beats a provider error halfway through an apply.
    condition     = can(regex("^[a-z0-9][a-z0-9-]*$", var.service))
    error_message = "service must be lowercase letters, digits and hyphens."
  }
}

variable "environment" {
  type        = string
  description = "Deployment environment."

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment must be dev, staging or prod."
  }
}

resource "random_id" "suffix" {
  byte_length = 2

  # Regenerate the suffix only when the identity changes. Without
  # keepers, touching an unrelated argument could rename the bucket,
  # and renaming a bucket means a new bucket.
  keepers = {
    service     = var.service
    environment = var.environment
  }
}

locals {
  bucket_name = "${var.service}-${var.environment}-${random_id.suffix.hex}"
}

output "bucket_name" {
  description = "Name to hand to the bucket resource in the calling module."
  value       = local.bucket_name
}
