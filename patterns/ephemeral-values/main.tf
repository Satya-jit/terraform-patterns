# A generated password and an externally issued token, delivered into a
# Kubernetes Secret without either one landing in state or a saved plan.
#
# Two different sources, one sink:
#   - the password is generated fresh on every run by an ephemeral
#     random_password, so it only exists in memory for that run
#   - the token arrives through an ephemeral variable, which is how a
#     value minted outside Terraform (CI, a secret manager CLI) gets in
# Both end at data_wo, the write-only argument on kubernetes_secret_v1.
# The provider sends them to the API server, then Terraform forgets them.
#
# Try it without a cluster:
#   terraform init
#   terraform validate
#   terraform test        # kubernetes is mocked, random is real
# A real plan/apply needs a cluster and the token:
#   TF_VAR_api_token=... terraform apply

terraform {
  # Ephemeral variables and resources landed in Terraform 1.10, but
  # write-only arguments need 1.11, so 1.11 is the floor here.
  # OpenTofu shipped both together in 1.11, so the same floor works
  # there — it's the one case where the two tools agree on the number
  # for different reasons.
  required_version = ">= 1.11"

  required_providers {
    random = {
      source = "hashicorp/random"
      # The ephemeral random_password arrived in 3.7.0. The managed
      # resource of the same name is older and stores its result.
      version = ">= 3.7"
    }
    kubernetes = {
      source = "hashicorp/kubernetes"
      # data_wo / data_wo_revision on kubernetes_secret_v1 arrived
      # in 2.36.0. Older providers only have data, which is stored.
      version = ">= 2.36"
    }
  }
}

variable "namespace" {
  type        = string
  description = "Namespace the Secret lives in."
  default     = "app"
}

variable "secret_name" {
  type        = string
  description = "Name of the Secret the app reads its credentials from."
  default     = "app-credentials"
}

variable "api_token" {
  type        = string
  description = "Token issued outside Terraform. Passed in per run, never stored."
  sensitive   = true
  # ephemeral is the part that keeps it out of state and plan files.
  # sensitive alone only hides it from terminal output — the value
  # would still sit in state in plain text.
  ephemeral = true
}

variable "secret_revision" {
  type        = number
  description = "Bump this to rotate. It's the only part Terraform can diff."
  default     = 1

  validation {
    condition     = var.secret_revision >= 1 && floor(var.secret_revision) == var.secret_revision
    error_message = "secret_revision must be a whole number, 1 or higher."
  }
}

# Generated in memory on every run, then thrown away. On its own this
# is useless — a password nobody recorded helps no one. It only earns
# its keep because data_wo below writes it somewhere durable (the
# Secret) in the same run, and only in runs where the revision moved.
ephemeral "random_password" "db" {
  length  = 24
  special = false
}

resource "kubernetes_secret_v1" "app" {
  metadata {
    name      = var.secret_name
    namespace = var.namespace
  }

  # Write-only: sent to the API server on create, and again only when
  # data_wo_revision changes. State records data_wo as null. That's
  # also why changing var.api_token on its own produces an empty
  # plan — Terraform can't diff a value it never kept. Rotation is a
  # deliberate act here: new token in, revision bumped, one apply.
  data_wo = {
    password  = ephemeral.random_password.db.result
    api-token = var.api_token
  }
  data_wo_revision = var.secret_revision
}

# Only non-secret facts come back out. A root module output can't be
# ephemeral, so anything derived from the password or token has
# nowhere legal to go — which is rather the point.
output "secret" {
  description = "Where the credentials live, and which revision is live."
  value = {
    namespace = kubernetes_secret_v1.app.metadata[0].namespace
    name      = kubernetes_secret_v1.app.metadata[0].name
    revision  = kubernetes_secret_v1.app.data_wo_revision
  }
}
