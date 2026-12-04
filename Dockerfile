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

# Preinstall Go deadcode, staticcheck & golangci-lint analyzers into /usr/local/bin (accessible to root & uid=10000)
RUN GOTOOLCHAIN=auto GOBIN=/usr/local/bin go install golang.org/x/tools/cmd/deadcode@latest \
    && GOTOOLCHAIN=auto GOBIN=/usr/local/bin go install honnef.co/go/tools/cmd/staticcheck@latest \
    && curl -sSfL https://raw.githubusercontent.com/golangci/golangci-lint/HEAD/install.sh | sh -s -- -b /usr/local/bin \
    && chmod 0755 /usr/local/bin/golangci-lint \
    && golangci-lint --version \
    && shellcheck --version \
    && go clean -cache -modcache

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
