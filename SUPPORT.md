# Support

## Rust Support Policy

This project uses **Rust 1.100.1** as its Minimum Supported Rust Version (MSRV),
as declared in [`rust-toolchain.toml`](rust-toolchain.toml). The pinned toolchain
and the MSRV are the same — `1.100.1` is both the CI/development toolchain and the
minimum version at which the project guarantees compatibility.

### Policy details

- **MSRV: Rust 1.100.1** — all CI, testing, and build targets must pass on this
  version or newer.
- The [`soroban-sdk = "=21.7.7"]` dependency is pinned to work with this MSRV.
  Dependency updates must remain compatible with Rust 1.100.1.
- The locked dependency graph (`--locked`) is used in CI and is recommended for
  local development to ensure reproducible builds.

### Testing and build targets

The following CI checks validate the declared policy:

- **Build (Wasm)** — builds the `wasm32-unknown-unknown` target with the MSRV.
- **Test** — runs `cargo test --workspace --locked` with the MSRV.
- **Clippy** — runs `cargo clippy --workspace --all-targets --locked` with the MSRV.

If a dependency update requires a newer MSRV, the policy must be updated
accordingly in `SUPPORT.md` and `rust-toolchain.toml`.

- **Usage and API questions:** open a GitHub issue with the `question` label and
  include the toolchain, network, and reproduction steps.
- **Bugs:** use the bug report template and include a minimal local test case.
- **Security reports:** follow [SECURITY.md](./SECURITY.md); do not publish
  sensitive vulnerability details in a public issue.
- **Contributions:** see [CONTRIBUTING.md](./CONTRIBUTING.md) and open a pull
  request with focused tests.

No funded support channel or response-time commitment is currently established
(`TODO`). The project is community-maintained.
