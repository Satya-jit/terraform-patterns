# Native tests: `terraform test` (or `tofu test`) discovers this file,
# runs each block in order, and tears down whatever it created.
#
# The mock is the interesting part. random_id.hex is computed — in a
# real plan it's "(known after apply)", so any assertion about the
# final bucket name would be guesswork. mock_provider replaces the
# whole random provider with a fake that returns the values below, no
# credentials and no real resources involved. Swap random for google
# or aws and the same trick tests a module that would otherwise need
# a sandbox account to exercise.

mock_provider "random" {
  mock_resource "random_id" {
    defaults = {
      hex = "a1b2"
    }
  }
}

variables {
  service     = "app-uploads"
  environment = "prod"
}

run "name_is_service_env_suffix" {
  # apply, not plan: even mocked, computed attributes only settle
  # during apply. With a mock that's free — nothing real is created,
  # and the test framework destroys it afterwards.
  command = apply

  assert {
    condition     = output.bucket_name == "app-uploads-prod-a1b2"
    error_message = "bucket name drifted from the naming convention: ${output.bucket_name}"
  }

  assert {
    condition     = random_id.suffix.keepers["environment"] == "prod"
    error_message = "suffix keepers must pin the environment, or a rename can slip through"
  }
}

run "rejects_unknown_environment" {
  command = plan

  variables {
    environment = "production"
  }

  # expect_failures turns "this should error" into a passing test.
  # Without it, loosening the validation later would go unnoticed —
  # the happy-path runs would still pass.
  expect_failures = [
    var.environment,
  ]
}

run "rejects_uppercase_service" {
  command = plan

  variables {
    service = "App-Uploads"
  }

  expect_failures = [
    var.service,
  ]
}
