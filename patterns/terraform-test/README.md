# Native tests with mock providers

**Analogy:** a flight simulator. The controls, instruments and failure
modes are real; the plane isn't. You can practise the engine-out
landing a hundred times without burning fuel or bending metal — and
when the checklist changes, the simulator is where you find out the
new procedure is wrong.

That's what `terraform test` with `mock_provider` does for a module.
Before this existed (Terraform 1.6 for the test framework, 1.7 for
mocking; OpenTofu 1.8 for mocking), testing a module meant Terratest
against a real sandbox account: slow, credentialed, and flaky in all
the ways cloud APIs are flaky. Most teams quietly skipped it.

## The code

`main.tf` is a deliberately small naming module: service + environment
+ a `random_id` suffix, because bucket names are global and the good
ones are taken. Two variable validations guard the inputs.
`tests/naming.tftest.hcl` mocks the random provider so
`random_id.suffix.hex` returns a known value, then checks three
things: the name follows the convention, the suffix keepers pin the
environment, and bad inputs are rejected (`expect_failures`).

Run it:

```sh
terraform init   # fetches the random provider; no credentials needed
terraform test
```

Swap `random` for `google` or `aws` and nothing about the shape
changes — that's the point. The mock stands in for a provider whose
real resources you'd need an account, a budget and a cleanup job to
exercise.

## Details that matter

- **Mocked computed values settle at apply, not plan.** Even with
  `defaults` set, asserting on `output.bucket_name` in a `plan` run
  fails because computed attributes are still unknown. `command =
  apply` with a mock is free: nothing real is created and the
  framework tears it down. Use `plan` runs for validation tests,
  where no computed value is involved.
- **`expect_failures` is half the value.** Happy-path assertions
  survive someone loosening a validation; a run that expects
  `var.environment` to be rejected doesn't. Every validation block
  deserves a failing-input run next to it.
- **Mock defaults are a contract you're inventing.** The mock returns
  `hex = "a1b2"` because we told it to. If the real provider changes
  the format of an attribute, mocked tests keep passing while real
  applies break. Mock the provider, but keep one real plan in CI
  against a sandbox (or at least `validate` + a plan with fake
  credentials where the provider allows it) so format drift has
  somewhere to show up.
- **Assertions can read resources, not just outputs.** Checking
  `random_id.suffix.keepers` catches a rename-risk regression that
  the output alone wouldn't show. Test the invariants, not only the
  interface.

## When to use / when not to

Use it for any module other people consume: naming, tagging, IAM
policy shape, "this variable combination must be rejected". That's
the logic that breaks silently in a refactor. Don't bother mocking
your way through a one-off root module that only you apply — a
reviewed plan is the test there. And mocks can't tell you whether
the cloud will accept the thing (quota, name collisions, IAM
permissions); they tell you whether *your code* asks for what you
meant.

## Production trade-off

The win is a test suite that runs in seconds in CI with no cloud
credentials, so it actually runs on every PR instead of nightly-if-
someone-remembers. The cost is a second source of truth: mock
defaults that must be kept honest against the real provider. Budget
for that — pin provider versions, read the changelog on bumps, and
treat a mock that needs frequent updating as a smell that the module
is coupled to provider internals it shouldn't know about.

Tested with Terraform 1.9.8: `fmt -check`, `init`, `validate`, and
`terraform test` — 3 runs pass. Not run under OpenTofu here; the
syntax used (`mock_provider`, `expect_failures`) is supported there
from 1.8, but that's from the docs, not from running it.
