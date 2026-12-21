# Contributing to Blocksmith-Forge Contracts

Thank you for contributing! Please follow these guidelines to keep the contracts safe, deterministic, and easy to review. If you are new to AMMs or Soroban terminology used in this repository, see the [Contributor Glossary](docs/GLOSSARY.md).

## Choosing and claiming an issue

Comment on the issue with your approach and wait for a maintainer to assign it
before starting. If several people volunteer, the maintainer selects an assignee.
Check the assignee field before opening a competing PR. Ask for clarification in
the same thread, including the expected behavior and any examples in question.

**Proposed timing pending maintainer confirmation.** After seven days from
assignment without a linked PR, maintainers may release the claim. If you need
more time, post a progress update and request an extension before then. Link
your PR by putting `Closes #N` in its description for each issue it resolves.

| Label | Meaning |
| --- | --- |
| `good first issue` | A scoped task suitable for a first contribution. |
| `help wanted` | Maintainers welcome contributors. |
| `bug` | Existing behavior needs correction. |
| `enhancement` | New functionality or an improvement. |
| `documentation`, `docs` | Guides, examples or reference documentation. |
| `tests` | Test coverage or test infrastructure. |
| `ci` | Continuous integration and automated checks. |
| `security` | Security review or hardening. Follow SECURITY.md for private reports. |
| `dependencies` | Dependency changes. |
| `github_actions` | GitHub Actions workflow dependencies. |
| `rust` | Rust code or ecosystem updates. |
| `complexity:low`, `complexity:medium`, `complexity:high` | Estimated implementation difficulty, from small changes to substantial work. |
| `Stellar Wave` | Work tracked in the Stellar Wave program. |
| `question` | A request for guidance or clarification. |
| `duplicate` | Another issue already tracks this work. |
| `invalid` | The report does not describe an actionable issue. |
| `wontfix` | Maintainers have declined the change. |

## Development Workflow

1. Fork the repository and create a branch from `main` (e.g., `fix/swap-rounding`, `feat/factory`).
2. Ensure the pinned Rust toolchain from `rust-toolchain.toml` is installed:
   ```bash
   rustup show
   ```
3. Make focused, minimal changes and include unit + integration tests for any modified behavior.
4. Run all local checks before opening a PR:
   ```bash
   cargo fmt --all -- --check
   cargo clippy --workspace --all-targets --locked -- -D warnings
   cargo test --workspace --locked
   cargo build --target wasm32-unknown-unknown --release --locked
   ```
   (Or run `just check` / `make check`.)

## Coverage Policy

The `Coverage` CI job (`.github/workflows/ci.yml`) runs `cargo llvm-cov --workspace --locked`, uploads `lcov.info`, writes a summary table to the GitHub Actions step summary, and enforces a minimum line-coverage floor (`COVERAGE_MIN_LINES`, currently `90%`).

- **Baseline and headroom**: The floor is set below the measured workspace baseline (~98.7% lines, ~96.6% regions) so routine refactors do not cause brittle failures while meaningful coverage regressions fail CI with a clear summary.
- **Assertion quality over raw percentages**: Line coverage only shows which lines were executed during tests; it **does not prove correctness or security**. Never add shallow tests that merely execute code without asserting state transitions, return values, authorization checks, error variants, or invariants.
- **Updating the threshold**: When meaningful contract or test changes shift the baseline, measure the new workspace coverage (`just coverage` or the `Coverage` CI job summary), update `COVERAGE_MIN_LINES` in `.github/workflows/ci.yml`, and document the measured baseline and rationale in the pull request description for maintainer review.

## Documentation Checks

Pull requests automatically run Markdown linting and link checking in the `Docs Lint & Links` CI job (`.github/workflows/ci.yml`):

- **Markdown lint**: configured in [`.markdownlint.json`](.markdownlint.json) and checked with `markdownlint-cli2`.
- **Link checking**: configured in [`lychee.toml`](lychee.toml) and checked with `lychee`.

You can run both checks locally if you have the tools installed:

```bash
npx markdownlint-cli2 "**/*.md" "!target/**"
lychee --config lychee.toml "**/*.md"
```

## Shell Script Checks

The `Shell Scripts` CI job runs `bash -n` and [ShellCheck](https://www.shellcheck.net/) on every script in `scripts/*.sh`. ShellCheck is pinned to the version and SHA-256 in `.github/workflows/ci.yml`. The job only parses the scripts; it never runs them against a network. To run the same checks locally:

```bash
for f in scripts/*.sh; do bash -n "$f"; done
shellcheck scripts/*.sh
```

## Pinned GitHub Actions

Every `uses:` reference in `.github/workflows/` is pinned to a full commit SHA, with the release it came from in a trailing comment:

```yaml
- uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
```

Dependabot (`.github/dependabot.yml`) opens weekly update PRs for these pins and updates the SHA and the version comment together. When adding or bumping an action by hand, resolve the SHA from the upstream repository's release tag (for example `gh api repos/actions/checkout/commits/v7.0.1 --jq .sha`) rather than copying it from another project.

## Repository protection recommendations

Configure branch protection (or a ruleset) for `main` to require the complete CI workflow to pass and at least one approving review before merge. Require branches to be up to date if that matches the repository's merge policy. These are recommendations; repository settings have not been inspected or changed here.

The GitHub Actions workflows also include nightly CI, CodeQL scanning,
release-please, stale-issue handling, and PR labeling. Confirm the required
checks and workflow permissions in repository settings before enabling merges.

## Commit Style

We use [Conventional Commits](https://www.conventionalcommits.org/):

- `feat(scope): ...` — new contract capability or tooling
- `fix(scope): ...` — bug or security fix
- `test(scope): ...` — new or updated tests
- `docs(scope): ...` — documentation updates
- `ci(scope): ...` / `chore(scope): ...` — CI, build, or maintenance

## Security Expectations

- All public entrypoints, types, fields, and errors must have rustdoc comments.
- Never use `unwrap()` or `panic!` on untrusted user inputs in contract code; return `ContractError`.
- Keep state mutations before external `TokenClient` calls (Checks-Effects-Interactions).
- Never commit `.env` files, secret keys, or build artifacts (`target/`, `*.wasm`).
