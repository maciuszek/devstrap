# devstrap

Small, explicit project-development bootstrapper. The first templates focus on
Claude or Codex isolation in a Dev Container and a minimal Nix dev shell.

## Prerequisites

`devstrap` itself is a small Bash tool, but the generated development
environments rely on a few host-side pieces. Install these before using the
Dev Container workflow:

- **Docker** — the Docker daemon must be running, and your user must be able to
  access it. `docker info` should succeed without `sudo`.
- **Visual Studio Code** — used to open and manage the generated Dev Container.
- **VS Code Dev Containers extension** — extension ID
  `ms-vscode-remote.remote-containers`.
- **Network access for the initial container build** — VS Code/Docker need to
  pull the base image and Dev Container features the first time the container is
  built.

The `claude` container template installs **Claude Code**, **Node.js**, and
**Nix** inside the container. They do not need to be installed on the host for
that workflow. The `codex` template installs the **Codex VS Code extension**
and **Nix** in the container. The extension bundles its backend; no separate
Codex CLI or Node.js installation is needed.

If you use `--shell nix` and want to run `nix develop` directly on the host,
then the host also needs a Nix installation with flakes enabled. If the project
is opened in either generated Dev Container, Nix is already provided there.

### NixOS baseline

For a NixOS/Home Manager equivalent of the prerequisites above (Docker, VS
Code, and the Dev Containers extension), see
[docs/NIXOS_INSTALL.md](docs/NIXOS_INSTALL.md#nixos-baseline).

## Usage

```bash
devstrap --container codex --shell nix
devstrap --container claude --shell nix
```

Or select either component independently:

```bash
devstrap --container claude
devstrap --shell nix
```

By default the current directory is the target. You can also use:

```bash
devstrap --container claude --project-dir ~/src/example
```

`devstrap` validates every requested component before writing anything. It refuses to merge with an existing `.devcontainer/`, or with an existing `flake.nix` / `flake.lock` when the Nix dev shell is requested. Conflicts are grouped by component and all detected conflicts are listed.
There is intentionally no `--force` option in the initial version.

## Opening an initialized project in VS Code

After `devstrap` has created the project configuration, open the project folder
in VS Code:

```bash
cd ~/src/example
code .
```

Then open the Command Palette and run:

```text
Dev Containers: Reopen in Container
```

VS Code will build the container on the first run and reopen the same project
with the workspace mounted inside the container. Both templates use `/workspace/<project-name>` as the container workspace and runs the VS Code
remote session as the unprivileged `vscode` user.

If the project is not already open in VS Code, you can instead use the Command
Palette command:

```text
Dev Containers: Open Folder in Container...
```

and select the project directory.

On the first build, pulling the base image and features can take a little time.
Claude Code asks you to sign in when you first use a newly initialized project.
For Codex, open its sidebar in the container window and sign in with your
ChatGPT account.

Both templates persist agent state in per-project Docker named volumes:

| Agent | Volume | Directory and environment variable |
| --- | --- | --- |
| Claude | `claude-code-config-${devcontainerId}` | `/home/vscode/.claude` (`CLAUDE_CONFIG_DIR`) |
| Codex | `codex-config-${devcontainerId}` | `/home/vscode/.codex` (`CODEX_HOME`) |

Normal rebuilds reuse these volumes, preserving saved logins, settings, session
history, logs stored under those directories, and saved memories. Login expiry
and each agent's own retention settings still apply. The volumes are outside
the repository. Removing a volume deletes its state; changing `devcontainerId`
selects a different volume. Switching templates does not delete the other
agent's volume or share its state.

Claude's local auto-memory is normally enabled. The Codex template explicitly
sets `cli_auth_credentials_store = "file"` so login state stays in the mounted
directory, and `features.memories = true` to enable local memories. Memory
generation runs in the background and is separate from chat history. Each
project and agent has its own memory store; ChatGPT web memories are separate.
Keep shared project rules in `AGENTS.md`.

See [Claude memory](https://code.claude.com/docs/en/memory),
[Codex memories](https://learn.chatgpt.com/docs/customization/memories), and
[Codex credential storage](https://learn.chatgpt.com/docs/auth#credential-storage).

Once the container opens, the integrated terminal can be used to sanity-check
the environment:

```bash
pwd
whoami
nix --version
# Claude template only:
claude --version
```

For a generated Nix dev shell, enter it from the container terminal with:

```bash
nix develop
```

If `.devcontainer/` is later changed, use:
`Dev Containers: Rebuild and Reopen in Container` so VS Code rebuilds the
container from the updated configuration.

### Git access

VS Code Dev Containers normally copies the host Git configuration and reuses
its HTTPS credential helper or forwards its running SSH agent. The templates
rely on that integration instead of copying private keys into the image. Git
access still depends on the host's authentication setup.

Check identity and the push connection from the container terminal:

```bash
git config --get user.name
git config --get user.email
git push --dry-run
```

The dry run does not publish commits. Managed agent rules restricting Git
commands do not prevent a person from pushing in the terminal.
See [VS Code Git credential sharing](https://code.visualstudio.com/remote/advancedcontainers/sharing-git-credentials).

## Templates

### `--container claude`

Creates `.devcontainer/` with:

- Claude Code installed as a Dev Container feature.
- Nix and Node Dev Container features.
- A root-owned, read-only Claude managed policy.
- Denials for privilege escalation, common destructive filesystem/disk
  commands, destructive Git operations, and edits under `/etc`.
- A workspace bind mount exposing only the selected repository.
- A per-project Docker named volume at `/home/vscode/.claude`, with
  `CLAUDE_CONFIG_DIR` pointed there so Claude authentication, settings, session
  history, and auto-memory survive container rebuilds without being stored in
  the repository.
- VS Code configured to open Claude Code in the panel by default.
- A post-generation recommendation containing a generic `CLAUDE.md`
  safety-boundaries section for the user to review and add to the project
  instructions. It intentionally overlaps the managed policy while being
  broader advisory guidance for the agent.

The template is generalized from the devcontainer used by `setup_nixos`.
Project-specific NixOS installer restrictions are intentionally not part of the
generic policy or the printed safety-boundaries recommendation.

### `--container codex`

Creates `.devcontainer/` with:

- The official `openai.chatgpt` extension installed in the remote container.
  Dev Containers installs the current stable Marketplace release by ID; this
  is separate from any version pinned in your host's NixOS configuration.
- The Nix feature, using the existing feature lock. No Node feature or
  standalone Codex CLI is installed.
- A workspace bind mount at `/workspace/<project-name>` and the `vscode` user.
- A per-project state volume at `/home/vscode/.codex`, also set as `CODEX_HOME`.
  The image creates this directory with `vscode` ownership before the first
  volume mount; `postCreateCommand` checks it is writable.
- Explicit file-based login storage and local memories enabled in the Codex
  defaults, with saved state kept in that volume.
- Root-owned Codex defaults and requirements at `/etc/codex/config.toml` and
  `/etc/codex/requirements.toml`. The current backend must support permission
  profiles (Codex 0.138.0 or later). The defaults select workspace access and
  human approval for escalation; requirements permit read-only or workspace
  access and prevent selecting full access or disabling approvals.
- Docker's `no-new-privileges` flag, which prevents setuid programs such as
  the base image's `sudo` from elevating the remote user's privileges.
- Managed command-prefix denials for common privilege/disk/removal commands
  and Git mutations. The Codex template blocks all direct `rm` and `git reset`
  commands, rather than just the destructive flags blocked by Claude's template.
- A suggested `AGENTS.md` safety-boundaries section printed for review.
  Existing agent instructions are never overwritten or automatically merged.

Use the local Codex agent in the **container window** so its commands execute
there. Installing Codex on the host does not move a host session into the
container. Cloud-delegated tasks also use their own environment configuration.
Codex does not automatically apply Claude's managed settings or read
`CLAUDE.md` by default; put project guidance in `AGENTS.md`.

These are separate controls: the container limits exposed host files, the
Codex sandbox limits ordinary command execution, managed requirements constrain
permission choices, and `AGENTS.md` provides behavioural guidance. Prefix rules
are not a general command firewall: scripts, interpreters, absolute paths, and
alternate argument forms can perform operations a simple prefix does not
match. Do not treat this as exact parity with Claude's permission patterns.
Neither template prevents deletion of files inside the writable project mount;
keep recoverable Git checkpoints and backups.

After the first build, verify in the container terminal:

```bash
pwd                         # /workspace/<project-name>
whoami                      # vscode
test -w "$CODEX_HOME"        # exit 0
nix --version
sudo -n true                # must fail; no-new-privileges blocks escalation
```

In Codex, ask it to report `pwd` and create a small disposable file inside the
project. Check that the permission setting is workspace access, approval review
is assigned to you, and full access cannot be selected. Rebuild once and
confirm Codex remains signed in and the state directory is still writable.
These runtime checks require a real Docker build; the generator's tests do not
prove container isolation or authentication persistence.

Keep Codex's Linux sandbox enabled. Some Docker/host security profiles block
nested user namespaces or bubblewrap. If a sandboxed command fails for that
reason, stop and inspect the error and host policy; this template intentionally
does not add privileged mode, `SYS_ADMIN`, an unconfined seccomp profile, or a
full-access fallback. Do not remove these controls merely to make a test pass.

References: [Codex IDE settings](https://learn.chatgpt.com/docs/developer-settings?surface=ide),
[managed configuration](https://learn.chatgpt.com/docs/enterprise/managed-configuration),
and [permissions](https://learn.chatgpt.com/docs/permissions).

### `--shell nix`

Creates a minimal `flake.nix` with an `x86_64-linux` development shell based on
NixOS 26.05 nixpkgs, with `nixfmt` and `shellcheck`; projects are expected to
customize their own tool list.

### `--shell bash`

Creates the same kind of `flake.nix`, curated for bash-script-heavy projects
instead: `shellcheck` and `bats`.

After generation:

```bash
nix develop
```

## Install

Both installer modes make the command available as `~/bin/devstrap`. The
default links it at your checkout:

```bash
./install.sh
```

Templates are then read from the checkout, so edits to it — including new
templates — take effect on the next run without reinstalling. The trade is that
the checkout has to stay put; moving or deleting it breaks the command.

For an install that doesn't depend on the checkout, copy the runtime into
`~/.local/share/devstrap` instead:

```bash
./install.sh --standalone
```

That one is a snapshot: re-run it to pick up later changes. Either mode asks
before replacing an existing `~/bin/devstrap` or an existing standalone
runtime, and both print how to uninstall.

See [`docs/NIXOS_INSTALL.md`](docs/NIXOS_INSTALL.md) for declarative PATH setup.

## Dogfooding

This repository uses its own `codex` container template and `bash` Nix dev-shell
template. Shared agent guidance lives in `AGENTS.md`; `CLAUDE.md` imports that
file for anyone using Claude. The `claude` template remains available.

## Development

The test suite and linter come from this repository's own Nix dev shell:

```bash
nix develop        # bats, shellcheck
bats tests/
shellcheck bin/devstrap install.sh tests/*.bats
```

Or without entering the shell:

```bash
nix develop --command bats tests/
```

`tests/devstrap.bats` covers `bin/devstrap` and `tests/install.bats` covers
`install.sh`, both end to end. The suite is self-contained: every generated
project goes into a temporary directory, and the installer tests point
`DEST_DIR` and `BIN_DIR` at temporary directories too, so running them never
writes to `~/bin`, `~/.local/share/devstrap`, or anywhere else in `$HOME`.

## Scope

The initial version deliberately stays small:

- two container templates: `claude`, `codex`
- two dev-shell templates: `nix`, `bash`
- explicit flags
- no overwrite/merge behavior

Additional templates should be added when a real project needs them rather than
pre-building a large framework. Under the default install a new template is
usable as soon as it exists in the checkout, so adding one is just a matter of
creating `templates/container/<name>/` or `templates/shell/<name>/` and
teaching `bin/devstrap` to accept the name.
