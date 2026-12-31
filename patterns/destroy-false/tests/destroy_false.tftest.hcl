# The tests pin the shape of the config. The actual forget-vs-destroy
# behaviour lives in plan output and state, which the test framework
# can't assert on — that part is the manual sequence in main.tf.

run "both_resources_planned" {
  command = plan

  assert {
    condition     = terraform_data.keep.input == "pretend this is a backup bucket"
    error_message = "keep should carry the backup-bucket stand-in value"
  }

  assert {
    condition     = terraform_data.ephemeral.input == "scratch space, safe to delete"
    error_message = "ephemeral should stay unprotected and ordinary"
  }
}

run "generation_bump_plans_a_replacement" {
  command = plan

  variables {
    generation = "v2"
  }

  assert {
    condition     = terraform_data.keep.triggers_replace == "v2"
    error_message = "bumping generation should change the replacement trigger"
  }
}
