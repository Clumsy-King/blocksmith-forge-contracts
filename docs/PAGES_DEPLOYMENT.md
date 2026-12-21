# GitHub Pages Deployment — Configuration and Verification

This document tracks the GitHub Pages configuration and publication
verification steps for the project documentation site built from
[docs/index.md](index.md) via
[`.github/workflows/pages.yml`](../.github/workflows/pages.yml), as tracked in
[REVIEW_CHECKLIST.md](../REVIEW_CHECKLIST.md).

## Workflow Overview

The workflow `.github/workflows/pages.yml` (`Publish documentation`) runs on
pushes to `main` touching `docs/**` or `.github/workflows/pages.yml`, and on
manual `workflow_dispatch`:

- Permissions: `contents: read`, `pages: write`, `id-token: write`
- `build` job: `actions/configure-pages@v5`, `actions/jekyll-build-pages@v1`
  (with `source: ./docs`, `destination: ./_site`), and
  `actions/upload-pages-artifact@v5`
- `deploy` job: `actions/deploy-pages@v4` targeting the `github-pages`
  environment

## Required Repository Settings

A repository maintainer with admin access must configure the following in
GitHub under **Settings → Pages** and **Settings → Environments**:

| Setting | Required Value | Notes |
| --- | --- | --- |
| Build and deployment source | **GitHub Actions** | Must use Actions workflow, not branch-based Jekyll publishing |
| Workflow permissions (`pages.yml`) | `contents: read`, `pages: write`, `id-token: write` | Already declared in `.github/workflows/pages.yml` |
| `github-pages` environment branch policy | Allow `main` | Required so `deploy` can publish from `main` |

## Expected Project Documentation URL

- Expected project URL (once enabled and deployed on `blocksmith-forge/blocksmith-forge-contracts`):
  `https://blocksmith-forge.github.io/blocksmith-forge-contracts/` (**Unverified / TODO**)

## How to Enable and Verify

A repository maintainer with admin access to
`blocksmith-forge/blocksmith-forge-contracts` can enable Pages and verify a
successful deployment with:

```bash
# 1. Enable GitHub Pages with GitHub Actions as the build/deployment source
gh api -X POST repos/blocksmith-forge/blocksmith-forge-contracts/pages \
  -f build_type=workflow

# (If Pages already exists with legacy branch mode, switch it with PUT)
gh api -X PUT repos/blocksmith-forge/blocksmith-forge-contracts/pages \
  -f build_type=workflow

# 2. Trigger the workflow manually and wait for completion
gh workflow run pages.yml -R blocksmith-forge/blocksmith-forge-contracts --ref main
gh run list -R blocksmith-forge/blocksmith-forge-contracts --workflow pages.yml --limit 5

# 3. Verify the configured Pages source and live HTTP reachability
gh api repos/blocksmith-forge/blocksmith-forge-contracts/pages
curl -I https://blocksmith-forge.github.io/blocksmith-forge-contracts/
```

## Repository-Level Constraints

- GitHub Pages enablement is a repository-level setting and **cannot be
  configured from within this source checkout**.
- In the current environment, `gh auth status` is unauthenticated and the local
  remote points to a fork rather than
  `blocksmith-forge/blocksmith-forge-contracts`, so repository settings and live
  publication cannot be verified from this workspace.
- Publication is **not claimed** until a maintainer enables GitHub Actions as
  the Pages source, records a successful `.github/workflows/pages.yml` run, and
  confirms the live URL returns HTTP 200.

## Publication Verification Record

| Item | Value |
| --- | --- |
| Pages deployment source | `TODO` (must be `workflow` / GitHub Actions) |
| Published documentation URL | `TODO` (expected `https://blocksmith-forge.github.io/blocksmith-forge-contracts/`) |
| Verified workflow run URL / ID | `TODO` |
| Deployed commit SHA | `TODO` |
| Verified HTTP status | `TODO` |
