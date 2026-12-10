# herdr-runner worker node bootstrap

This machine is a herdr-core worker node with a minimal image: SSH, tailscale,
node, npm, bash, git, curl, and passwordless sudo. `pi` was installed into the
PVC by the init script. `hc` was installed by the client via
`hc machine add --install`.

Follow this document to install the full toolchain, set up secrets, and prepare
the machine for work. Everything installed into `~/bin`, `~/.local`, and
`~/venvs` persists across pod restarts. System packages (`apk`) are
auto-reinstalled on every start from a persisted package list in the PVC.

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

### System packages via apk (auto-reinstalled from PVC list on restart)

| Tool    | Packages                          | Notes |
| ------- | --------------------------------- | ----- |
| python3 | `python3 py3-pip`                 | needed for az venv |
| unzip   | `unzip`                           | needed for aws-cli installer |

Task-specific tools (e.g. openscad for 3D modeling, ffmpeg for media
processing, kubectl for Kubernetes) are installed on demand — see
[Task-specific tools](#task-specific-tools).

## Installation

Run each step with the bash tool. Check for existing installations first and
skip if already present.

### 1. System packages needed for installs

```bash
sudo apk add --no-cache python3 py3-pip unzip
```

### 2. gh (GitHub CLI) — static binary into ~/bin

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

### 3. aws-cli v2 — installer bundle into ~/bin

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

### 4. az (Azure CLI) — Python venv into ~/venvs/az

The venv persists in the PVC. Build dependencies are installed temporarily and
removed after; runtime libraries (python3, libffi, openssl) stay.

```bash
sudo apk add --no-cache python3 py3-pip python3-dev gcc musl-dev libffi-dev openssl-dev linux-headers cargo

python3 -m venv ~/venvs/az
~/venvs/az/bin/pip install --no-cache-dir --upgrade pip
~/venvs/az/bin/pip install --no-cache-dir azure-cli==2.94.1
find ~/venvs/az -name __pycache__ -prune -exec rm -rf {} +
ln -sf ~/venvs/az/bin/az ~/bin/az

# Remove build-only packages; keep python3 and runtime libs.
sudo apk del python3-dev gcc musl-dev libffi-dev openssl-dev linux-headers cargo

az version
```

## Task-specific tools

Install additional tools as the work requires. All three methods persist
across pod restarts — apk packages via an auto-reinstall list in the PVC,
static binaries and pip venvs directly in the PVC.

### Install via apk (auto-reinstalled on restart)

`apk add` installs to the container layer, which is wiped on restart. To make
apk packages survive, add them to a persisted list at `~/.config/apkg-packages.txt`.
The init script reads this file on every pod start and reinstalls everything
in it.

```bash
# Example: openscad for 3D modeling
sudo apk add --no-cache openscad
echo openscad >> ~/.config/apkg-packages.txt
openscad --version

# Example: ffmpeg for media processing
sudo apk add --no-cache ffmpeg
echo ffmpeg >> ~/.config/apkg-packages.txt
ffmpeg -version
```

To remove a tool that is no longer needed:

```bash
sudo apk del openscad
sed -i '/^openscad$/d' ~/.config/apkg-packages.txt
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

## Post-restart repair

After a pod restart, PVC tools (pi, gh, aws, az) are still present in `~/bin`
and `~/venvs`. The init script automatically reinstalls:

- Core system packages: `python3 py3-pip unzip`
- Task-specific packages from `~/.config/apkg-packages.txt`

No manual repair is needed. If something is missing, verify the package list:

```bash
cat ~/.config/apkg-packages.txt
```

And check that the init script ran (see pod logs on startup).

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
| system  | `sudo apk upgrade` |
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
