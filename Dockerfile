# herdr-runner: a minimal ssh host for herdr-core (hc).
#
# The image contains only openssh-server and the init scripts that configure
# sudo and the apk-to-PVC extraction mechanism. No tools are pre-installed —
# the client installs hc, pi, and the full toolchain (see the bootstrap document
# maintained outside this repo).

ARG BASE=lscr.io/linuxserver/openssh-server:10.3_p1-r2-ls246

FROM ${BASE}

COPY root/ /
