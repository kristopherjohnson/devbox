# Repository Guidelines

## Project Overview

A single-container Docker image that provides an ARM64 Linux remote development environment. It bundles Rust, Python, TypeScript/Node.js, Go, C/C++, C# (.NET), JavaScript, and Shell tooling with sshd, tmux, and mosh for persistent remote sessions.

Target platform: `linux/arm64` (Apple Silicon-native).  
Base image: `ubuntu:24.04`.  
Published image: `oldmankris/devbox`.

## Architecture & Data Flow

```
Host (macOS ARM64)
  └── docker build / docker run
        └── devbox container (ubuntu:24.04)
              ├── sshd (TCP 22) ←── ssh / mosh clients
              ├── tmux, mosh
              └── language toolchains
                    ├── Rust   (rustup, system-wide /usr/local/cargo)
                    ├── Python (python3 + uv, per-user /home/dev/.local)
                    ├── Node   (nodejs 20 + npm, system-wide)
                    ├── Go     (tarball /usr/local/go, per-user /home/dev/go)
                    ├── C/C++  (clang, cmake, apt packages)
                    ├── .NET   (install script /usr/local/dotnet)
                    └── OmniSharp LSP (/usr/local/omnisharp)
```

- **Build-time**: Dockerfile installs all toolchains and creates a non-root `dev` user.
- **Run-time**: Container starts `sshd` in the foreground (`CMD ["/usr/sbin/sshd", "-D"]`).
- **Interaction**: Users SSH in as `dev` or run commands via `docker exec -u dev <container> bash -lc "..."`.
- **Test-time**: `test.sh` builds the image, starts a throwaway container, runs `docker exec` assertions, then stops and removes the container via a `trap`.

## Key Directories

This is a flat repository; all source files live at the project root.

| Path | Purpose |
|---|---|
| `Dockerfile` | Image definition (system packages, toolchains, user setup, sshd) |
| `Justfile` | Task runner (build, run, test, publish, clean) |
| `test.sh` | Smoke-test harness (builds image, validates every language stack) |
| `README.md` | Usage docs, tooling matrix, per-language quick-start examples |

## Development Commands

```bash
# Build the image
just build

# Run the full smoke-test suite (builds image + starts container + tests + cleanup)
just test

# Launch a long-running container with SSH and Mosh ports forwarded
just run

# Publish to Docker Hub (tags as oldmankris/devbox)
just publish

# Stop and remove the running container
just stop

# Remove local image and container
just clean
```

### Running tests directly

```bash
./test.sh
```

## Code Conventions & Common Patterns

### Dockerfile

- **Multi-tool installation strategy**: apt for system packages, `curl|tar` for language runtimes (Go, .NET, shfmt, OmniSharp), `rustup` for Rust, `npm -g` for Node tools, `uv tool install` for Python tools, `go install` for Go tools.
- **System-wide vs per-user**: Runtimes (Rust, Go, Node, .NET) are installed system-wide so the `dev` user can use them immediately. Python and Go *tools* are installed under the `dev` user (`/home/dev/.local/bin`, `/home/dev/go/bin`) so their binaries are writable without root.
- **Environment setup**: Common environment variables (`PATH`, `RUSTUP_HOME`, `CARGO_HOME`, `GOROOT`, `GOPATH`, `DOTNET_ROOT`) are written to `/etc/profile.d/devbox.sh` so login shells load them automatically; `/home/dev/.bashrc` sources that file so non-login shells also see them.
- **Security defaults**: Root SSH login is disabled; password authentication is disabled when an SSH `authorized_keys` file is mounted, otherwise a random password is generated at container start and printed in the logs; the `dev` user has passwordless sudo.
- **Cleanup discipline**: Every `RUN apt-get install` ends with `&& rm -rf /var/lib/apt/lists/*`.

### Test script (`test.sh`)

- `set -euo pipefail` is active.
- **Trap cleanup**: `trap cleanup EXIT` ensures the test container is always removed, even on failure.
- **Counter gotcha**: `((PASS++))` evaluates to 0 when `PASS` is 0, which `set -e` treats as a failure. Always append `|| true` to arithmetic increments in this file.
- **Assertion style**: Each test is a single shell command passed to `docker exec -u dev <container> bash -lc "..."`. Output is suppressed with `>/dev/null 2>&1`; only PASS/FAIL is printed.

### Version pinning

| Tool | Pin method |
|---|---|
| Go | Exact tarball URL with SHA-256 checksum verification |
| Node | NodeSource setup_22.x (major version) |
| .NET | Install script `--channel 8.0` (latest patch) |
| shfmt | Exact GitHub release binary with SHA-256 checksum verification |
| OmniSharp | Exact GitHub release tarball with SHA-256 checksum verification |
| Rust | Exact toolchain version (`1.98.0`) via `rustup --default-toolchain` |
| Python tools | Exact versions (`ruff==0.16.5`, `pylint==4.0.8`, `mypy==2.3.1`) via `uv tool install` |
| Node tools | Exact versions (`typescript@7.0.2`, `prettier@3.9.6`, `eslint@10.9.1`, etc.) via `npm install -g` |
| Go tools | Exact module versions (`gopls@v0.16.2`, `goimports@v0.25.1`, `staticcheck@v0.5.1`) via `go install` |

## Important Files

- **`Dockerfile`** — Core image definition. Changing this invalidates the build and should be followed by `just test`.
- **`test.sh`** — The source of truth for what "working" means. When adding a new language or tool, add a build/run test and an availability test here.
- **`Justfile`** — Orchestration layer. New tasks should follow the existing pattern of using `{{image}}` and `{{container}}` variables.
- **`README.md`** — Must stay in sync with the tooling matrix in `Dockerfile`. When adding a language, update the table and add a usage example.

## Runtime/Tooling Preferences

- **Container runtime**: Docker Desktop or Docker Engine with Buildx.
- **Task runner**: `just` (not Make).
- **Shell**: Bash for all scripts.
- **Platform flag**: Always pass `--platform linux/arm64` to `docker build` and `docker run`.

## Testing & QA

- **No external test framework**: `test.sh` uses plain shell functions.
- **Coverage**: Every language must have (1) a build-and-run test, and (2) a formatter/linter/LSP availability test.
- **Execution**: Tests run inside the built container via `docker exec`; they validate the actual image, not the host.
- **Failure behavior**: Any failed assertion causes the script to exit non-zero after printing the pass/fail tally.
- **Recommended workflow after changes**:
  1. Edit `Dockerfile`
  2. Run `just test`
  3. If tests pass, update `README.md` tooling matrix and examples
