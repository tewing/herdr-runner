# herdr-runner: an ssh host for herdr-core (hc) with the pi coding agent.
# A Mac client connects with `hc machine add <user>@<host>`, which runs
# `ssh <host> hc connect`. sshd listens on 2222; /config is the user's home.
FROM lscr.io/linuxserver/openssh-server:10.3_p1-r2-ls246

# Static herdr-core builds from https://releases.herdr.dev/core/<version>/.
ARG HC_VERSION=0.1.23
ARG HC_SHA256_AMD64=c2779a183d8dae5183e08a3492b7fcb24e95d5da26386428365a884a9c02066d
ARG HC_SHA256_ARM64=7ea2d4a3ed1d5b8b93331f72666aabf6e219dc73c1791a84ab4ff4a6ef93483d
# npm @earendil-works/pi-coding-agent, the same pi version pi-durable runs.
ARG PI_VERSION=1.6.0
ARG TARGETARCH

# pi needs node to run, bash for its shell tool and git for repos.
RUN apk add --no-cache nodejs npm bash git curl \
 && case "$TARGETARCH" in \
      amd64) arch=x86_64; sum=$HC_SHA256_AMD64 ;; \
      arm64) arch=aarch64; sum=$HC_SHA256_ARM64 ;; \
      *) echo "no herdr-core build for $TARGETARCH" >&2; exit 1 ;; \
    esac \
 && curl -fsSL -o /tmp/hc.tar.gz "https://releases.herdr.dev/core/$HC_VERSION/herdr-core-linux-$arch.tar.gz" \
 && echo "$sum  /tmp/hc.tar.gz" | sha256sum -c - \
 && tar -xzf /tmp/hc.tar.gz -C /usr/local/bin herdr-core \
 && ln -s herdr-core /usr/local/bin/hc \
 && rm /tmp/hc.tar.gz \
 && npm install --global "@earendil-works/pi-coding-agent@$PI_VERSION" \
 && npm cache clean --force \
 && hc --version && pi --version

# Runtime pi config from env (key, default model); see the script.
COPY root/ /
