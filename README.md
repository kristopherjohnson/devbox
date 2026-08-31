# ARM64 Linux Dev Environment

Dockerized development environment for **linux/arm64** (Apple Silicon-native) with Rust, Python, TypeScript, Go, C/C++, C#, JavaScript, and common tooling.

## Base Image

- `ubuntu:24.04`

## Included Tooling

| Language | Toolchain | Formatters / Linters | LSP | Versions |
|---|---|---|---|---|
| Rust | `rustup`, `cargo` | `rustfmt`, `clippy` | `rust-analyzer` | 1.98.0 |
| Python | `python3`, `pip`, `uv` | `ruff`, `pylint`, `mypy` | `pyright` | ruff 0.16.5, pylint 4.0.8, mypy 2.3.1, pyright 1.1.413 |
| TypeScript / Node.js | `node` 22, `npm` | `typescript`, `prettier`, `eslint` | `typescript-language-server` | TypeScript 7.0.2, Prettier 3.9.6, ESLint 10.9.1, TS-LS 6.0.0 |
| JavaScript | `node` 22, `npm` | `prettier`, `eslint` | `typescript-language-server` | — |
| Go | `go` 1.23 | `gofmt`, `goimports`, `staticcheck`, `go vet` | `gopls` | gopls 0.16.2, goimports 0.25.1, staticcheck 0.5.1 |
| C / C++ | `clang`, `build-essential` | `clang-format`, `clang-tidy` | `clangd` | — |
| C# / .NET | `dotnet` 8 | `dotnet format` | `OmniSharp` | OmniSharp 1.39.11 |
| Shell | `bash` | `shellcheck`, `shfmt` | `bash-language-server` | shfmt 3.9.0, Bash-LS 5.6.0 |
| Build | `cmake`, `ninja-build`, `pkg-config` | — | — | — |

## System Services

- `sshd` — SSH remote access
- `mosh` — Mobile shell (UDP-based, tolerant of roaming/intermittent connections)
- `tmux` — Terminal multiplexing

## Prerequisites

- Docker Desktop or Docker Engine with Buildx
- On Apple Silicon, Docker defaults to `linux/arm64`; explicit `--platform linux/arm64` is optional but recommended

## Build

```bash
docker build --platform linux/arm64 -t devbox .
```

## Run

### Basic (SSH only)

```bash
docker run --platform linux/arm64 -p 2222:22 -d devbox
```

### With Mosh support

Mosh requires a UDP port range forwarded into the container. A small range is used to avoid conflicts with ephemeral ports on the host (especially on macOS):

```bash
docker run --platform linux/arm64 \
  -p 2222:22 \
  -p 60000-60050:60000-60050/udp \
  -d devbox
```

### With SSH key authentication

Mount an `authorized_keys` file into the container. When a non-empty key file is present, password authentication is disabled automatically:

```bash
docker run --platform linux/arm64 \
  -p 2222:22 \
  -v "$HOME/.ssh/id_rsa.pub:/home/dev/.ssh/authorized_keys:ro" \
  -d devbox
```

## Authentication

- **Username:** `dev`
- **Password:** randomly generated when the container starts (printed in the container logs)
- **Sudo:** passwordless `sudo` enabled
- **Root login over SSH:** disabled

If you do not mount an SSH key, retrieve the generated password from the logs:

```bash
docker logs <container-name> | grep "dev user password"
```

## Connect

### SSH

```bash
ssh -p 2222 dev@localhost
```

### Mosh

```bash
mosh -p 60000-60050 dev@localhost --ssh="ssh -p 2222"
```

## VSCode DevContainer

This image can be used as a [VSCode DevContainer](https://code.visualstudio.com/docs/devcontainers/containers).
Open the repository in VSCode, run **Dev Containers: Reopen in Container**, and select the `ARM64 DevBox` configuration.

The DevContainer:

- Builds the image from the root `Dockerfile` with `--platform linux/arm64`.
- Connects as the `dev` user (passwordless `sudo` is available).
- Keeps the container alive with VSCode's default command; the entrypoint detects this and skips SSH/password setup.
- Pre-installs language extensions for Rust, Python, TypeScript, Go, C/C++, C#, and shell scripts.

### Notes

- `updateRemoteUserUID` is disabled because toolchains such as Rust/Cargo and Go are installed system-wide with group-write access. If your host UID does not match the container's `dev` user (UID 1000), file ownership on bind mounts may differ on Linux hosts. On macOS hosts Docker Desktop handles the mapping transparently.
- If you need Docker inside the container, add the Docker-in-Docker DevContainer feature to `.devcontainer/devcontainer.json`.

## Usage Examples

### Rust

```bash
cargo new hello
cd hello && cargo build && cargo clippy && cargo fmt --check
```

### Python

```bash
uv init hello-py
cd hello-py && uv add requests
ruff check .
mypy src/
```

Or with standard `python3` / `pip`:

```bash
python3 -m venv .venv
source .venv/bin/activate
pip install requests
```

### TypeScript

```bash
npx tsc --init
npx eslint .      # requires an ESLint 10+ flat config
npx prettier --check .
```

### C / C++

```bash
clang++ -std=c++17 -Wall -Wextra main.cpp -o main
clang-format -i main.cpp
clang-tidy main.cpp
```

### Go

```bash
go mod init example.com/hello
go get .
go build .
go vet ./...
staticcheck ./...
goimports -w .
```

### C#

```bash
dotnet new console -o hello-cs
cd hello-cs && dotnet build && dotnet run
dotnet format
```

### JavaScript

```bash
echo 'console.log("hello js");' > hello.js && node hello.js
eslint hello.js      # requires an ESLint 10+ flat config
prettier --check hello.js
```

### Shell

```bash
shellcheck script.sh
shfmt -w script.sh
```

## Notes

- Root login via SSH is disabled for security; use the `dev` user.
- Rust is installed system-wide (`/usr/local/cargo`) so the `dev` user can run `cargo` and `rustup` without a separate installation.
- The container starts `sshd` in the foreground by default. Override `CMD` if you want a different entrypoint.
- For persistent project data, mount a host directory:
  ```bash
  docker run ... -v "$(pwd)/projects:/home/dev/projects" devbox
  ```
- Tool versions are pinned in the Dockerfile and verified with SHA-256 checksums where possible. Update the matrix above when bumping versions.
