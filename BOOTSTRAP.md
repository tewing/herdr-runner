# herdr-runner worker node bootstrap

This machine is a herdr-core worker node with a minimal image: SSH, tailscale,
node, npm, bash, git, curl, and passwordless sudo. `pi` was installed into the
PVC by the init script. `hc` was installed by the client via
`hc machine add --install`.

Follow this document to install the full toolchain, set up secrets, and prepare
the machine for work. Everything persists across pod restarts in the PVC
(`/config`): `pi` in `~/.local`, apk packages in `~/apk-root`, static binaries
in `~/bin`, Python venvs in `~/venvs`, repos and worktrees in `~/repos` and
`~/wt`. The init script extracts core packages (`python3`, `py3-pip`, `unzip`)
and any task-specific packages listed in `~/.config/apkg-packages.txt` into the
PVC on every start, re-fetching only when the list or Alpine version changes.

## Current state

| Component  | Location            | Persists? |
| ---------- | ------------------- | --------- |
| SSH server | container (port 2222) | no      |
| tailscale  | sidecar             | state in PVC |
| node, npm  | /usr/bin            | no        |
| bash, git, curl | /usr/bin       | no        |
| sudo (NOPASSWD) | container      | no        |
| pi         | ~/bin/pi → ~/.local | **yes**   |
| hc         | installed by client | **yes**   |
| apk packages | ~/apk-root (extracted) | **yes** |
| ~/bin      | /config/bin         | **yes**   |

## Toolchain

### Static binaries → ~/bin (persistent)

| Tool         | Version  | Source |
| ------------ | -------- | ------ |
| gh (GitHub CLI) | 2.97.0 | https://github.com/cli/cli/releases |
| aws-cli v2   | latest   | https://awscli.amazonaws.com |

### Python venvs → ~/venvs (persistent)

| Tool         | Version  | Source |
| ------------ | -------- | ------ |
| az (Azure CLI) | 2.94.1 | pip: `azure-cli` |

### apk packages → ~/apk-root (persistent)

| Tool    | Packages                          | Notes |
| ------- | --------------------------------- | ----- |
| python3 | `python3 py3-pip`                 | needed for az venv |
| unzip   | `unzip`                           | needed for aws-cli installer |

The init script fetches and extracts these (plus any task-specific packages
from `~/.config/apkg-packages.txt`) into `/config/apk-root`. Environment
variables (`PATH`, `LD_LIBRARY_PATH`, `PYTHONHOME`) are set up automatically
so the extracted binaries find their libraries. No network access is needed
on restart unless the package list or Alpine version changes.

## Installation

Run each step with the bash tool. Check for existing installations first and
skip if already present. Core packages (python3, py3-pip, unzip) are already
extracted into `~/apk-root` by the init script — no need to install them.

### 1. gh (GitHub CLI) — static binary into ~/bin

```bash
ARCH=$(uname -m)
case "$ARCH" in
  x86_64)  gh_arch=amd64 ;;
  aarch64) gh_arch=arm64 ;;
  *) echo "unsupported arch: $ARCH" >&2; exit 1 ;;
esac

GH_VERSION=2.97.0
curl -fsSL "https://github.com/cli/cli/releases/download/v${GH_VERSION}/gh_${GH_VERSION}_linux_${gh_arch}.tar.gz" \
  | tar xz -C /tmp
install -m 0755 "/tmp/gh_${GH_VERSION}_linux_${gh_arch}/bin/gh" ~/bin/gh
rm -rf "/tmp/gh_${GH_VERSION}_linux_${gh_arch}"
gh --version
```

### 2. aws-cli v2 — installer bundle into ~/bin

```bash
ARCH=$(uname -m)
case "$ARCH" in
  x86_64)  aws_arch=x86_64 ;;
  aarch64) aws_arch=aarch64 ;;
  *) echo "unsupported arch: $ARCH" >&2; exit 1 ;;
esac

curl -fsSL "https://awscli.amazonaws.com/awscli-exe-linux-${aws_arch}.zip" -o /tmp/awscliv2.zip
unzip -q /tmp/awscliv2.zip -d /tmp
/tmp/aws/install --install-dir ~/lib/aws-cli --bin-dir ~/bin
rm -rf /tmp/aws /tmp/awscliv2.zip
aws --version
```

### 3. az (Azure CLI) — Python venv into ~/venvs/az

The venv persists in the PVC. python3 is already available from `~/apk-root`
(via `PYTHONHOME`/`LD_LIBRARY_PATH` set by the init script). Build dependencies
are installed temporarily via `apk add` (ephemeral) and removed after.

```bash
# Install build-only packages (ephemeral — gone after restart, only needed now).
sudo apk add --no-cache python3-dev gcc musl-dev libffi-dev openssl-dev linux-headers cargo

# Create the venv using the PVC python3.
python3 -m venv ~/venvs/az
~/venvs/az/bin/pip install --no-cache-dir --upgrade pip
~/venvs/az/bin/pip install --no-cache-dir azure-cli==2.94.1
find ~/venvs/az -name __pycache__ -prune -exec rm -rf {} +
ln -sf ~/venvs/az/bin/az ~/bin/az

# Remove build-only packages.
sudo apk del python3-dev gcc musl-dev libffi-dev openssl-dev linux-headers cargo

az version
```

## Task-specific tools

Install additional tools as the work requires. All three methods persist
across pod restarts — apk packages are extracted into `~/apk-root` (PVC),
static binaries and pip venvs live directly in the PVC.

### Install via apk (extracted to ~/apk-root, persistent)

Add the package to `~/.config/apkg-packages.txt`. The init script fetches and
extracts it (with all dependencies) into `~/apk-root` on the next start, or
immediately with `apk fetch`:

```bash
# Example: ffmpeg for media processing
# Add to the persisted list so the init script maintains it:
echo ffmpeg >> ~/.config/apkg-packages.txt

# Install now (don't wait for next restart):
sudo apk fetch --recursive --stdout ffmpeg | tar xz -C ~/apk-root 2>/dev/null || {
  cd /tmp && sudo apk fetch --recursive ffmpeg && for f in *.apk; do sudo tar xz -C ~/apk-root < "$f" 2>/dev/null; done; rm -f /tmp/*.apk
}
ffmpeg -version
```

To remove a tool that is no longer needed:

```bash
sed -i '/^ffmpeg$/d' ~/.config/apkg-packages.txt
# The extracted files remain in ~/apk-root until manually cleaned or
# the init script re-extracts from the updated list.
```

Lines starting with `#` in the package list are ignored, so you can comment
out a package temporarily without removing the line.

### Install as static binary → ~/bin (persistent)

Static binaries live in `~/bin` in the PVC and survive restarts directly:

```bash
# Example: terraform
ARCH=$(uname -m); case "$ARCH" in x86_64) arch=amd64;; aarch64) arch=arm64;; esac
TF_VERSION=1.9.8
curl -fsSL "https://releases.hashicorp.com/terraform/${TF_VERSION}/terraform_${TF_VERSION}_linux_${arch}.zip" -o /tmp/tf.zip
unzip -o /tmp/tf.zip -d ~/bin
rm /tmp/tf.zip
terraform version
```

### Install via pip into ~/venvs (persistent)

```bash
# Example: a Python CLI tool
python3 -m venv ~/venvs/<tool>
~/venvs/<tool>/bin/pip install <package>
ln -sf ~/venvs/<tool>/bin/<command> ~/bin/<command>
```

## Post-restart behavior

After a pod restart, everything is still available — no manual repair needed:

- `pi`, `hc`, static binaries in `~/bin`, venvs in `~/venvs` persist in the PVC.
- apk packages in `~/apk-root` persist in the PVC.
- The init script re-extracts packages only if `~/.config/apkg-packages.txt`
  changed or the Alpine version changed. Otherwise it just sets up
  `PATH`, `LD_LIBRARY_PATH`, and `PYTHONHOME`.
- Build-only packages installed via `sudo apk add` during bootstrap (gcc, dev
  headers) are gone. Reinstall them only if you need to build something:
  ```bash
  sudo apk add --no-cache gcc musl-dev python3-dev libffi-dev openssl-dev
  ```

## Secrets

Secrets authorize tools to reach external sources. This section defines the
mechanism; actual credentials are configured separately.

### Where secrets live

| Location | Purpose |
| -------- | ------- |
| `~/secrets/env.sh` | Shell script that exports API keys, tokens, and config env vars |
| `~/.ssh/` | SSH keys for git and herdr-core |
| `~/.aws/` | AWS CLI credentials (`credentials`, `config`) |
| `~/.config/gh/` | GitHub CLI auth token |
| `~/.azure/` | Azure CLI auth state |

### Loading secrets

Source the env script at the start of a session so all tools inherit the
environment:

```bash
source ~/secrets/env.sh
```

For automatic loading in interactive shells, add to `~/.bashrc`:

```bash
[ -f ~/secrets/env.sh ] && source ~/secrets/env.sh
```

For non-interactive SSH commands (hc exec, ssh host <cmd>), set the env vars in
sshd via `SetEnv` or pass them through hc.

### What each tool needs

| Tool | Env vars / config |
| ---- | ----------------- |
| pi   | `ANTHROPIC_API_KEY`, `OPENAI_API_KEY`, `OLLAMA_API_KEY`, etc. (see pi providers) |
| gh   | `GH_TOKEN` or `gh auth login` |
| aws  | `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`, `AWS_REGION` or `aws configure` |
| az   | `az login` (interactive) or service principal env vars |
| git  | SSH keys in `~/.ssh/` or `GH_TOKEN` for HTTPS |

Specific credential values and authorization scoping are configured in a
dedicated session.

## Git worktrees

All repositories use git worktrees from bare clones. This gives each branch its
own working directory while sharing a single object store.

### Clone a repo as bare

```bash
mkdir -p ~/repos
git clone --bare https://github.com/org/repo.git ~/repos/repo.git
```

### Create worktrees

```bash
mkdir -p ~/wt
git -C ~/repos/repo.git worktree add ~/wt/repo-main main
git -C ~/repos/repo.git worktree add ~/wt/repo-feature feature-branch
```

### Work in a worktree

```bash
cd ~/wt/repo-main
pi   # start a coding session in this worktree
```

### List worktrees

```bash
git -C ~/repos/repo.git worktree list
```

### Remove a worktree when done

```bash
git -C ~/repos/repo.git worktree remove ~/wt/repo-feature
```

## MCPs

Install MCP (Model Context Protocol) servers to give pi extra tools and
resources.

### Add a local stdio server

```bash
pi mcp add filesystem -- npx -y @modelcontextprotocol/server-filesystem ~/wt
pi mcp list
```

### Add a remote server

```bash
pi mcp add docs --url https://example.com/mcp --bearer-token-env-var DOCS_TOKEN
```

### Configure in settings

MCP servers are stored in `~/.pi/agent/mcp.json`. Edit directly or use
`pi mcp add` / `pi mcp remove`. Run `/reload` inside a pi session to pick up
changes made outside it.

## Using the machine

### Starting a coding session

```bash
cd ~/wt/repo-main
pi
```

### Running commands via herdr-core

From the client machine:

```bash
hc exec --on <node> 'gh repo list'
hc run --on <node> 'cd ~/wt/repo-main && pi'
hc attach   # attach to the running terminal
```

### Upgrading tools

| Tool    | Command |
| ------- | ------- |
| pi      | `npm update --prefix ~/.local @earendil-works/pi-coding-agent` |
| gh      | Re-run the gh install step with a new `GH_VERSION` |
| aws-cli | Re-run the aws-cli install step (downloads latest) |
| az      | `~/venvs/az/bin/pip install --upgrade azure-cli` |
| apk packages | Delete `~/.config/.apkg-packages.cached` to force re-extraction on next start, or run `apk fetch --recursive <pkg>` and extract to `~/apk-root` manually |
| hc      | `hc machine update --on <node>` (from client) |

### Verify the full toolchain

```bash
pi --version
hc --version
gh --version
aws --version
az version
git --version
node --version
```
