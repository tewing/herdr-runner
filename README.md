# herdr-runner

Minimal container image for a remote [herdr-core](https://herdr.dev) (`hc`)
worker node: `lscr.io/linuxserver/openssh-server` plus init scripts that
configure passwordless sudo and an apk-to-PVC extraction mechanism. No tools
are pre-installed — the client composes the entire environment.

```sh
hc machine add --install <user>@<host>   # pushes hc, connects
# client then installs basic tools, pi, and the full toolchain
```

Published as `ghcr.io/tewing/herdr-runner:<version>` (amd64 and arm64) by
`.github/workflows/image.yml`. Bump `VERSION` there on any change.

## Architecture

| Layer       | What                                          | Where          | Persists? |
| ----------- | --------------------------------------------- | -------------- | --------- |
| **Image**   | openssh-server, tailscale sidecar, sudo       | container      | no        |
| **Init**    | Configures sudo, extracts apk packages into PVC, sets up env vars | cont-init.d | no |
| **Client**  | Installs `hc`, `pi`, node, npm, bash, git, curl, and the full toolchain | ~/bin, ~/apk-root, ~/venvs, ~/.local | yes |

The image is intentionally bare. Everything lives in the PVC (`/config`):
`pi` in `~/.local`, apk packages in `~/apk-root`, static binaries in `~/bin`,
Python venvs in `~/venvs`, repos and worktrees in `~/repos` and `~/wt`.

The bootstrap document (maintained outside this repo) defines the toolchain,
installation steps, secrets, git worktrees, MCPs, and usage.

## How the apk-to-PVC mechanism works

The init script (`root/custom-cont-init.d/45-apk-pvc`) reads
`~/.config/apkg-packages.txt` on every pod start and extracts the listed
packages (with dependencies) into `~/apk-root` (PVC). It only re-fetches when
the list or Alpine version changes. Environment variables (`PATH`,
`LD_LIBRARY_PATH`, `PYTHONHOME`) are set up so extracted binaries find their
libraries in both login shells and non-interactive SSH commands.

## Runtime

sshd listens on 2222 and `/config` is the user's home, so put it on a volume.
Configure ssh with the base image's env (`USER_NAME`, `PUBLIC_KEY`,
`PASSWORD_ACCESS=false`, `PUID`/`PGID`).

`~/bin` (`/config/bin`) is on PATH for login shells and non-interactive ssh
commands, for static binaries you drop in.
