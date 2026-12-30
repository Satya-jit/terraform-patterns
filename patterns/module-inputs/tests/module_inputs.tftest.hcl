# The contract, pinned. If someone changes a default in the module,
# these tests are where that change has to be argued for.

run "defaults_fill_in" {
  command = plan

  assert {
    condition     = output.minimal.retention_days == 35
    error_message = "omitted retention_days should default to 35, got ${output.minimal.retention_days}"
  }

  assert {
    condition     = output.minimal.versioning == true
    error_message = "omitted versioning should default to true"
  }

  assert {
    condition     = output.minimal.lifecycle.abort_incomplete_multipart_days == 7
    error_message = "omitted lifecycle should default the nested attribute to 7"
  }

  assert {
    condition     = length(output.minimal.labels) == 0
    error_message = "omitted labels should default to an empty map, not null"
  }
}

run "overrides_are_kept" {
  command = plan

  assert {
    condition     = output.explicit.retention_days == 90 && output.explicit.versioning == false
    error_message = "explicit values must win over defaults"
  }

  assert {
    condition     = output.explicit.lifecycle.abort_incomplete_multipart_days == 3
    error_message = "nested override must win over the nested default"
  }
}

run "null_attribute_gets_the_default" {
  command = plan

  assert {
    condition     = output.null_attribute.retention_days == 35
    error_message = "retention_days = null should land on the default, got ${output.null_attribute.retention_days}"
  }
}

# The failure cases test the module directly, so the variable under
# test is the module's own input.
run "bad_name_is_rejected_at_the_boundary" {
  command = plan

  module {
    source = "./modules/backup-bucket"
  }

  variables {
    bucket = {
      name = "Not A Bucket!"
    }
  }

  expect_failures = [
    var.bucket,
  ]
}

run "silly_retention_is_rejected" {
  command = plan

  module {
    source = "./modules/backup-bucket"
  }

  variables {
    bucket = {
      name           = "app-backups"
      retention_days = 5000
    }
  }

  expect_failures = [
    var.bucket,
  ]
}
