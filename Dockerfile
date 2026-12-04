FROM golang:1.23-bookworm

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates \
    curl \
    wget \
    git \
    jq \
    python3 \
    python3-pip \
    python3-venv \
    ripgrep \
    shellcheck \
    sqlite3 \
    unzip \
    zip \
    file \
    less \
    procps \
    openssh-client \
    sudo \
    && rm -rf /var/lib/apt/lists/* \
    && ln -sf /usr/local/go/bin/go /usr/local/bin/go \
    && ln -sf /usr/local/go/bin/gofmt /usr/local/bin/gofmt

# Preinstall Go deadcode, staticcheck & pinned golangci-lint (v1.64.8)
RUN GOTOOLCHAIN=auto GOBIN=/usr/local/bin go install golang.org/x/tools/cmd/deadcode@latest \
    && GOTOOLCHAIN=auto GOBIN=/usr/local/bin go install honnef.co/go/tools/cmd/staticcheck@latest \
    && curl -sSfL https://raw.githubusercontent.com/golangci/golangci-lint/HEAD/install.sh | sh -s -- -b /usr/local/lib v1.64.8 \
    && mv /usr/local/lib/golangci-lint /usr/local/lib/golangci-lint.real \
    && chmod 0755 /usr/local/lib/golangci-lint.real \
    && mv /usr/bin/shellcheck /usr/local/lib/shellcheck.real \
    && chmod 0755 /usr/local/lib/shellcheck.real \
    && go clean -cache -modcache

# Install read-only guard wrappers & locked 7-linter config (prevents style noise or --fix abuse)
COPY config/golangci.yml /etc/gemini-sp/golangci.yml
COPY wrappers/golangci-lint /usr/local/bin/golangci-lint
COPY wrappers/shellcheck /usr/local/bin/shellcheck
RUN chmod 0444 /etc/gemini-sp/golangci.yml \
    && chmod 0755 /usr/local/bin/golangci-lint /usr/local/bin/shellcheck \
    && ln -sf /usr/local/bin/shellcheck /usr/bin/shellcheck

# Build-time self-test: verify whitelist config works and dangerous flags are physically blocked
RUN set -eu; \
    golangci-lint --version; \
    shellcheck --version; \
    TMPD="$(mktemp -d)"; \
    trap 'rm -rf "$TMPD"' EXIT; \
    printf 'module selftest\n\ngo 1.23\n' > "$TMPD/go.mod"; \
    printf 'package selftest\n\nfunc Add(a, b int) int { return a + b }\n' > "$TMPD/ok.go"; \
    (cd "$TMPD" && GOCACHE="$TMPD/gocache" GOLANGCI_LINT_CACHE="$TMPD/glcache" golangci-lint run ./...); \
    if (cd "$TMPD" && GOCACHE="$TMPD/gocache" GOLANGCI_LINT_CACHE="$TMPD/glcache" golangci-lint run --enable-all ./... >/dev/null 2>&1); then \
      echo "ERROR: golangci-lint --enable-all was not blocked" >&2; exit 1; \
    fi; \
    if (cd "$TMPD" && GOCACHE="$TMPD/gocache" GOLANGCI_LINT_CACHE="$TMPD/glcache" golangci-lint run --fix ./... >/dev/null 2>&1); then \
      echo "ERROR: golangci-lint --fix was not blocked" >&2; exit 1; \
    fi; \
    printf '#!/usr/bin/env bash\necho "ok"\n' > "$TMPD/ok.sh"; \
    shellcheck "$TMPD/ok.sh"; \
    if shellcheck -S style "$TMPD/ok.sh" >/dev/null 2>&1; then \
      echo "ERROR: shellcheck -S style was not blocked" >&2; exit 1; \
    fi

# Align with workspace-agent non-root sandbox user (uid=10000, gid=10000)
RUN groupadd -g 10000 sandbox \
    && useradd -u 10000 -g 10000 -m -s /bin/bash sandbox \
    && echo "sandbox ALL=(ALL) NOPASSWD:ALL" > /etc/sudoers.d/sandbox \
    && chmod 0440 /etc/sudoers.d/sandbox \
    && mkdir -p /home/sandbox/go/pkg/mod /home/sandbox/.cache/go-build \
    && chown -R 10000:10000 /home/sandbox

ENV HOME=/home/sandbox \
    GOPATH=/home/sandbox/go \
    GOCACHE=/home/sandbox/.cache/go-build \
    GOMODCACHE=/home/sandbox/go/pkg/mod \
    PATH="/home/sandbox/go/bin:/usr/local/go/bin:${PATH}"

WORKDIR /workspace
USER 10000:10000
