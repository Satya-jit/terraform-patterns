# Pattern: CI drift detection

**Analogy:** drift detection is a nightly stock-take. Instead of finding out
inventory is wrong when a customer orders, you count every night and get a
report of what changed.

**How:** a scheduled CI job runs `terraform plan -refresh-only -detailed-exitcode`
per project. Exit code 2 means "state no longer matches reality" — open an
issue / send an alert with the plan attached. No apply ever runs from this job.

**When to use:** multi-project estates where console changes happen.
**When not to:** if nobody owns triaging the alerts — noisy drift reports get
ignored within a month. Pair with a weekly review habit.

See `drift-check.yml` for a GitHub Actions version; the same shape works in
GitLab CI with `rules: - if: $CI_PIPELINE_SOURCE == "schedule"`.
