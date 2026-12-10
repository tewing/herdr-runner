# herdr-runner: a minimal ssh host for herdr-core (hc) with pi bootstrap.
#
# The image contains only openssh-server, node, npm, and basic shell tools.
# The herdr-core client installs `hc` on first contact (hc machine add --install).
# The init script installs `pi` into the PVC on first start.
# pi then installs the full toolchain by following /config/BOOTSTRAP.md.
#
# See BOOTSTRAP.md for the toolchain definition and bootstrap instructions.

ARG BASE=lscr.io/linuxserver/openssh-server:10.3_p1-r2-ls246

FROM ${BASE}

# Minimum to run pi and bootstrap: node+npm for pi, bash+git+curl for commands.
# sudo is in the base image; the init script configures NOPASSWD for the ssh user.
RUN apk add --no-cache nodejs npm bash git curl

COPY root/ /
COPY BOOTSTRAP.md /etc/herdr/BOOTSTRAP.md
