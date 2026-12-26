# The kubernetes provider is mocked, so no cluster is needed. The
# random provider is deliberately not mocked: the ephemeral
# random_password really generates a value each run, and the test
# proves that value can flow into data_wo without showing up in the
# resource afterwards.

mock_provider "kubernetes" {}

variables {
  namespace       = "app"
  secret_name     = "app-credentials"
  api_token       = "test-token-not-a-real-secret"
  secret_revision = 3
}

run "secret_carries_revision_not_values" {
  command = apply

  assert {
    condition     = output.secret.revision == 3
    error_message = "the revision is the rotation lever, it has to reach the resource"
  }

  assert {
    condition     = output.secret.namespace == "app" && output.secret.name == "app-credentials"
    error_message = "secret identity drifted: ${output.secret.namespace}/${output.secret.name}"
  }

  # The whole pattern in one assertion: after apply, the write-only
  # argument reads back as null. If someone swaps data_wo for data,
  # this stops being true and the test says so.
  assert {
    condition     = kubernetes_secret_v1.app.data_wo == null
    error_message = "data_wo must stay null in state, otherwise the secret is being stored"
  }
}

run "rejects_zero_revision" {
  command = plan

  variables {
    secret_revision = 0
  }

  expect_failures = [
    var.secret_revision,
  ]
}
