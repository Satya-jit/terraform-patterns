# The tests pin the difference between the three mechanisms, because
# that difference is the whole pattern. A warning that quietly became
# an error (or the reverse) would still pass a happy-path test.

run "prod_uses_default_retention" {
  command = plan

  variables {
    environment = "prod"
  }

  assert {
    condition     = output.retention_days == 35
    error_message = "prod should default to 35 days, got ${output.retention_days}."
  }
}

run "short_prod_retention_is_blocked" {
  command = plan

  variables {
    environment    = "prod"
    retention_days = 3
  }

  # The precondition is a hard stop. The check block fires too, and
  # here's the part that surprises people: in `terraform test` a
  # failed check is an error, not a warning. Both have to be listed,
  # or the run fails on the one you forgot.
  expect_failures = [
    terraform_data.backup_bucket,
    check.prod_not_on_dev_defaults,
  ]
}

run "long_retention_only_warns" {
  command = plan

  variables {
    environment    = "prod"
    retention_days = 180
  }

  # In a real plan this is only a warning and the apply goes through.
  # In terraform test it's an expected failure — which is useful: if
  # someone later deletes the check block, this run starts failing
  # and the conversation happens in review, not after a typo ships.
  expect_failures = [
    check.retention_not_extravagant,
  ]
  assert {
    condition     = output.retention_days == 180
    error_message = "a deliberate 180 days should plan cleanly, warning aside."
  }
}

run "dev_can_keep_it_short" {
  command = plan

  variables {
    environment    = "dev"
    retention_days = 3
  }

  assert {
    condition     = output.retention_days == 3
    error_message = "the 7-day floor is a prod rule, not a global one."
  }
}
