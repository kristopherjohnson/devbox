# Multi-language dev environment for linux/arm64
# Build: docker build --platform linux/arm64 -t devbox .
# Run:  docker run --platform linux/arm64 -p 2222:22 -p 60000-61000:60000-61000/udp -d devbox

FROM ubuntu:24.04

# Tool versions: update the README matrix when these change.
ARG GO_VERSION=1.23.4
ARG GO_SHA256=16e5017863a7f6071363782b1b8042eb12c6ca4f4cd71528b2123f0a1275b13e
ARG SHFMT_VERSION=3.9.0
ARG SHFMT_SHA256=5e511463068f3d27ae1b087fb597fb9e8ad865be2ac501964a222a834fc1c463
ARG OMNI_SHARP_VERSION=1.39.11
ARG OMNI_SHARP_SHA256=cc020991f5707fcbaba3a1d1caaae9bbef11363ff47d430f7b076abdd7e5dbbd
ARG RUST_VERSION=1.98.0
ARG NODE_VERSION=22
ARG DOTNET_CHANNEL=8.0

ENV DEBIAN_FRONTEND=noninteractive
ENV TZ=UTC

# ---------------------------------------------------------------------------
# Base system packages
# ---------------------------------------------------------------------------
RUN apt-get update && apt-get install -y --no-install-recommends \
    # Core utilities
    ca-certificates curl wget git git-lfs sudo htop less jq openssl openssh-client procps iproute2 \
    # Editors
    vim nano \
    # Network / remote access
    openssh-server mosh tmux \
    # Build chain
    build-essential pkg-config make ninja-build \
    cmake \
    # C/C++ toolchain + linters/formatters
    clang clang-format clang-tidy clang-tools clangd \
    # Python interpreter
    python3 python3-pip python3-venv python3-dev \
    # Shell linting
    shellcheck \
    # Clean up
    && rm -rf /var/lib/apt/lists/*

# Create the dev user early so subsequent system-wide installs can use the
# dev group for group-writable directories (e.g. Rust/Cargo).
RUN useradd -m -s /bin/bash dev

# ---------------------------------------------------------------------------
# Node.js (LTS) + TypeScript tooling
# ---------------------------------------------------------------------------
RUN curl -fsSL https://deb.nodesource.com/setup_${NODE_VERSION}.x | bash - \
    && apt-get install -y --no-install-recommends nodejs \
    && rm -rf /var/lib/apt/lists/* \
    && npm install -g \
        typescript@7.0.2 \
        prettier@3.9.6 \
        eslint@10.9.1 \
        typescript-language-server@6.0.0 \
        pyright@1.1.413 \
        bash-language-server@5.6.0

# ---------------------------------------------------------------------------
# Rust (via rustup) — installed system-wide so any user can invoke it
# ---------------------------------------------------------------------------
ENV RUSTUP_HOME=/usr/local/rustup
ENV CARGO_HOME=/usr/local/cargo
ENV PATH="/usr/local/cargo/bin:${PATH}"
RUN curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | \
    sh -s -- -y --default-toolchain ${RUST_VERSION} --no-modify-path \
    && rustup component add rustfmt clippy rust-analyzer \
    && chown -R root:dev ${RUSTUP_HOME} ${CARGO_HOME} \
    && chmod -R g+w ${RUSTUP_HOME} ${CARGO_HOME}

# ---------------------------------------------------------------------------
# uv (Python package manager)
# ---------------------------------------------------------------------------
RUN curl -LsSf https://astral.sh/uv/install.sh | sh \
    && install -m 755 /root/.local/bin/uv /usr/local/bin/uv

# ---------------------------------------------------------------------------
# shfmt (not packaged in Ubuntu)
# ---------------------------------------------------------------------------
RUN curl -L -o /usr/local/bin/shfmt \
    https://github.com/mvdan/sh/releases/download/v${SHFMT_VERSION}/shfmt_v${SHFMT_VERSION}_linux_arm64 \
    && echo "${SHFMT_SHA256}  /usr/local/bin/shfmt" | sha256sum -c - \
    && chmod +x /usr/local/bin/shfmt

# ---------------------------------------------------------------------------
# Go
# ---------------------------------------------------------------------------
ENV GOROOT=/usr/local/go
ENV GOPATH=/home/dev/go
ENV PATH="/usr/local/go/bin:${PATH}"
RUN curl -L https://go.dev/dl/go${GO_VERSION}.linux-arm64.tar.gz -o /tmp/go.tar.gz \
    && echo "${GO_SHA256}  /tmp/go.tar.gz" | sha256sum -c - \
    && tar -C /usr/local -xzf /tmp/go.tar.gz \
    && rm /tmp/go.tar.gz

# ---------------------------------------------------------------------------
# .NET
# ---------------------------------------------------------------------------
ENV DOTNET_ROOT=/usr/local/dotnet
ENV DOTNET_CLI_TELEMETRY_OPTOUT=1
ENV PATH="/usr/local/dotnet:/usr/local/omnisharp:${PATH}"
RUN curl -sSL https://dot.net/v1/dotnet-install.sh -o /tmp/dotnet-install.sh \
    && bash /tmp/dotnet-install.sh --channel ${DOTNET_CHANNEL} --install-dir /usr/local/dotnet \
    && rm /tmp/dotnet-install.sh \
    && mkdir -p /usr/local/omnisharp \
    && curl -L https://github.com/OmniSharp/omnisharp-roslyn/releases/download/v${OMNI_SHARP_VERSION}/omnisharp-linux-arm64-net6.0.tar.gz -o /tmp/omnisharp.tar.gz \
    && echo "${OMNI_SHARP_SHA256}  /tmp/omnisharp.tar.gz" | sha256sum -c - \
    && tar -C /usr/local/omnisharp -xzf /tmp/omnisharp.tar.gz \
    && rm /tmp/omnisharp.tar.gz

# ---------------------------------------------------------------------------
# Sudo configuration for the dev user
# ---------------------------------------------------------------------------
RUN usermod -aG sudo dev \
    && echo 'dev ALL=(ALL) NOPASSWD:ALL' > /etc/sudoers.d/dev \
    && chmod 440 /etc/sudoers.d/dev

# Set up environment for all users (login shells) and source it from .bashrc
# so non-login shells (e.g. docker exec without -l) also see it.
RUN printf 'export PATH="/usr/local/dotnet:/usr/local/omnisharp:/usr/local/go/bin:/usr/local/cargo/bin:/home/dev/.local/bin:/home/dev/go/bin:${PATH}"\nexport DOTNET_ROOT=/usr/local/dotnet\nexport RUSTUP_HOME=/usr/local/rustup\nexport CARGO_HOME=/usr/local/cargo\nexport GOROOT=/usr/local/go\nexport GOPATH=/home/dev/go\n' > /etc/profile.d/devbox.sh \
    && chmod 644 /etc/profile.d/devbox.sh \
    && printf 'source /etc/profile.d/devbox.sh\n' >> /home/dev/.bashrc \
    && chown -R dev:dev /home/dev

# Install Python and Go tools under dev user
USER dev
RUN uv tool install ruff==0.16.5 \
    && uv tool install pylint==4.0.8 \
    && uv tool install mypy==2.3.1 \
    && go install golang.org/x/tools/gopls@v0.16.2 \
    && go install golang.org/x/tools/cmd/goimports@v0.25.1 \
    && go install honnef.co/go/tools/cmd/staticcheck@v0.5.1
USER root

# ---------------------------------------------------------------------------
# SSH server setup
# ---------------------------------------------------------------------------
RUN mkdir -p /var/run/sshd \
    && mkdir -p /home/dev/.ssh \
    && chown dev:dev /home/dev/.ssh \
    && chmod 700 /home/dev/.ssh

COPY entrypoint.sh /entrypoint.sh
RUN chmod +x /entrypoint.sh

EXPOSE 22

# ---------------------------------------------------------------------------
# Default command: keep sshd in foreground
# ---------------------------------------------------------------------------
ENTRYPOINT ["/entrypoint.sh"]
CMD ["/usr/sbin/sshd", "-D"]
