# herdr-runner

Container image for a remote [herdr-core](https://herdr.dev) (`hc`) host with the pi coding agent: `lscr.io/linuxserver/openssh-server` plus `hc`, node, `@earendil-works/pi-coding-agent`, `gh`, `aws` and `az`.

```sh
hc machine add <user>@<host>   # runs `ssh <host> hc connect`
```

Published as `ghcr.io/tewing/herdr-runner:<version>` (amd64 and arm64) by `.github/workflows/image.yml`. Bump `VERSION` there on any change.

## Runtime

sshd listens on 2222 and `/config` is the user's home, so put it on a volume. Configure ssh with the base image's env (`USER_NAME`, `PUBLIC_KEY`, `PASSWORD_ACCESS=false`, `PUID`/`PGID`).

pi config comes from the environment at each start (`root/custom-cont-init.d/50-pi-config`):

| Input                                     | Effect                                                                                |
| ----------------------------------------- | ------------------------------------------------------------------------------------- |
| `/etc/pi/models.json` (optional mount)    | copied to `~/.pi/agent/models.json`, with `$OLLAMA_API_KEY` replaced by the env value |
| `PI_DEFAULT_PROVIDER`, `PI_DEFAULT_MODEL` | written into `~/.pi/agent/settings.json`                                              |

`~/bin` (`/config/bin`) is on PATH for login shells and non-interactive ssh commands, for static binaries you drop in.
