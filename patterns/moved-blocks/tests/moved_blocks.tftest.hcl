# Fresh-state behaviour only. terraform test can't start from a state
# file written by the old config, so the move itself is verified by
# hand (see README) — these runs just pin that the new shape plans
# cleanly and the moved blocks don't break a greenfield apply.

run "new_shape_plans_clean" {
  command = plan

  assert {
    condition     = output.policy_regions == tolist(["eu", "us"])
    error_message = "expected policies for eu and us, got ${join(",", output.policy_regions)}"
  }
}

run "apply_keeps_settings" {
  command = apply

  assert {
    condition     = output.bucket.retention_days == 35
    error_message = "retention should survive the move into the module"
  }
}
