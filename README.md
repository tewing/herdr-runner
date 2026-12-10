# herdr-runner

Minimal container image for a remote [herdr-core](https://herdr.dev) (`hc`)
worker node: `lscr.io/linuxserver/openssh-server` plus node, npm, and basic
shell tools. `hc` is installed by the client on first contact. `pi` is
installed into the PVC on first start. The full toolchain is then installed by
`pi` following [`BOOTSTRAP.md`](BOOTSTRAP.md).

```sh
hc machine add --install <user>@<host>   # pushes hc, connects
hc exec --on <host> 'pi'                  # start pi, then: read /config/BOOTSTRAP.md
```

Published as `ghcr.io/tewing/herdr-runner:<version>` (amd64 and arm64) by
`.github/workflows/image.yml`. Bump `VERSION` there on any change.

## Architecture

| Layer       | What                                          | Where          | Persists? |
| ----------- | --------------------------------------------- | -------------- | --------- |
| **Image**   | openssh-server, tailscale sidecar, node, npm, bash, git, curl, sudo | container | no  |
| **Init**    | Installs `pi` into PVC, configures sudo, places `BOOTSTRAP.md` | cont-init.d | no  |
| **Client**  | Installs `hc` via `hc machine add --install`  | ~/bin          | yes       |
| **Bootstrap** | `pi` follows `BOOTSTRAP.md` to install the full toolchain | ~/bin, ~/venvs, ~/repos | yes |

The image is intentionally thin. Everything that should survive a pod restart
lives in the PVC (`/config`): `pi`, `hc`, static binaries in `~/bin`, Python
venvs in `~/venvs`, repos and worktrees in `~/repos` and `~/wt`.

See [`BOOTSTRAP.md`](BOOTSTRAP.md) for the complete toolchain definition,
installation steps, secrets, git worktrees, MCPs, and usage.

## Runtime

sshd listens on 2222 and `/config` is the user's home, so put it on a volume.
Configure ssh with the base image's env (`USER_NAME`, `PUBLIC_KEY`,
`PASSWORD_ACCESS=false`, `PUID`/`PGID`).

`~/bin` (`/config/bin`) is on PATH for login shells and non-interactive ssh
commands, for static binaries you drop in.

pi config comes from the environment at each start
(`root/custom-cont-init.d/50-pi-config`):

| Input                                     | Effect                                                                                |
| ----------------------------------------- | ------------------------------------------------------------------------------------- |
| `/etc/pi/models.json` (optional mount)    | copied to `~/.pi/agent/models.json`, with `$OLLAMA_API_KEY` replaced by the env value |
| `PI_DEFAULT_PROVIDER`, `PI_DEFAULT_MODEL` | written into `~/.pi/agent/settings.json`                                              |

The init script (`root/custom-cont-init.d/45-install-pi`) also configures
passwordless sudo for the ssh user so `pi` can install system packages via
`apk` during bootstrap.
