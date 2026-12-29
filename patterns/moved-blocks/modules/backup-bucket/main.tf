# Stands in for the real bucket. terraform_data keeps the pattern
# runnable with no cloud account; swap in google_storage_bucket and
# the moved block in the root module only changes its `to` address.

variable "environment" {
  type        = string
  description = "Deployment environment."
}

variable "retention_days" {
  type        = number
  description = "How long backups are kept."
}

resource "terraform_data" "this" {
  input = {
    environment    = var.environment
    retention_days = var.retention_days
  }
}

output "settings" {
  description = "Effective bucket settings."
  value       = terraform_data.this.output
}
