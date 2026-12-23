#!/usr/bin/env bats

setup() {
  ROOT="$(cd -- "$BATS_TEST_DIRNAME/.." && pwd -P)"
  TMP="$(mktemp -d)"
}

teardown() {
  rm -rf "$TMP"
}

@test "both components on a clean project" {
  mkdir "$TMP/both"
  run "$ROOT/bin/devstrap" --container claude --shell nix --project-dir "$TMP/both"
  [ "$status" -eq 0 ]

  [ -f "$TMP/both/.devcontainer/devcontainer.json" ]
  [ -f "$TMP/both/.devcontainer/Dockerfile" ]
  [ -f "$TMP/both/.devcontainer/claude-managed-settings.json" ]
  [ -f "$TMP/both/.devcontainer/devcontainer-lock.json" ]
  [ -f "$TMP/both/flake.nix" ]

  grep -q '"name": "both"' "$TMP/both/.devcontainer/devcontainer.json"
  grep -q '/workspace/both' "$TMP/both/.devcontainer/devcontainer.json"
  # shellcheck disable=SC2016  # ${devcontainerId} must stay literal: it is a
  # Dev Containers variable resolved by VS Code, not by this shell.
  grep -Fq 'source=claude-code-config-${devcontainerId},target=/home/vscode/.claude,type=volume' "$TMP/both/.devcontainer/devcontainer.json"
  grep -q '"CLAUDE_CONFIG_DIR": "/home/vscode/.claude"' "$TMP/both/.devcontainer/devcontainer.json"
  grep -q '"claudeCode.preferredLocation": "panel"' "$TMP/both/.devcontainer/devcontainer.json"
  [[ "$output" == *"Recommended: review and add the following section to the project CLAUDE.md:"* ]]
  [[ "$output" == *"## Safety boundaries"* ]]
  [[ "$output" == *$'\ndevstrap: done' ]]
}

@test "bash shell template creates a shellcheck/bats flake" {
  mkdir "$TMP/bash-shell"
  run "$ROOT/bin/devstrap" --shell bash --project-dir "$TMP/bash-shell"
  [ "$status" -eq 0 ]
  [ -f "$TMP/bash-shell/flake.nix" ]
  grep -q "shellcheck" "$TMP/bash-shell/flake.nix"
  grep -q "bats" "$TMP/bash-shell/flake.nix"
}

@test "unknown shell template is rejected" {
  mkdir "$TMP/project"
  run "$ROOT/bin/devstrap" --shell rust --project-dir "$TMP/project"
  [ "$status" -ne 0 ]
  [[ "$output" == *"unknown shell template: rust"* ]]
  [ ! -e "$TMP/project/flake.nix" ]
}

@test "container-only must coexist with an existing dev shell" {
  mkdir "$TMP/container-only"
  touch "$TMP/container-only/flake.nix" "$TMP/container-only/flake.lock"
  run "$ROOT/bin/devstrap" --container claude --project-dir "$TMP/container-only"
  [ "$status" -eq 0 ]
  [ -d "$TMP/container-only/.devcontainer" ]
}

@test "shell-only must coexist with an existing devcontainer" {
  mkdir -p "$TMP/shell-only/.devcontainer"
  touch "$TMP/shell-only/.devcontainer/existing"
  run "$ROOT/bin/devstrap" --shell nix --project-dir "$TMP/shell-only"
  [ "$status" -eq 0 ]
  [ -f "$TMP/shell-only/flake.nix" ]
  [ -f "$TMP/shell-only/.devcontainer/existing" ]
}

@test "shell-only does not print Claude safety-boundaries guidance" {
  mkdir "$TMP/shell-guidance"
  run "$ROOT/bin/devstrap" --shell nix --project-dir "$TMP/shell-guidance"
  [ "$status" -eq 0 ]
  [[ "$output" != *"Recommended: review and add the following section to the project CLAUDE.md:"* ]]
  [[ "$output" != *"## Safety boundaries"* ]]
}

@test "missing Claude safety snippet fails before writing" {
  mkdir -p "$TMP/runtime/bin" "$TMP/runtime/templates/container/claude" "$TMP/project"
  cp "$ROOT/bin/devstrap" "$TMP/runtime/bin/devstrap"
  cp "$ROOT/templates/container/claude/Dockerfile" "$TMP/runtime/templates/container/claude/Dockerfile"
  cp "$ROOT/templates/container/claude/claude-managed-settings.json" "$TMP/runtime/templates/container/claude/claude-managed-settings.json"
  cp "$ROOT/templates/container/claude/devcontainer-lock.json" "$TMP/runtime/templates/container/claude/devcontainer-lock.json"
  cp "$ROOT/templates/container/claude/devcontainer.json" "$TMP/runtime/templates/container/claude/devcontainer.json"

  run "$TMP/runtime/bin/devstrap" --container claude --project-dir "$TMP/project"
  [ "$status" -ne 0 ]
  [[ "$output" == *"Claude safety-boundaries snippet not found"* ]]
  [ ! -e "$TMP/project/.devcontainer" ]
}

@test "missing container template input fails before writing" {
  mkdir -p "$TMP/runtime-input/bin" "$TMP/runtime-input/templates/container/claude" "$TMP/input-project"
  cp "$ROOT/bin/devstrap" "$TMP/runtime-input/bin/devstrap"
  cp "$ROOT/templates/container/claude/Dockerfile" "$TMP/runtime-input/templates/container/claude/Dockerfile"
  cp "$ROOT/templates/container/claude/claude-managed-settings.json" "$TMP/runtime-input/templates/container/claude/claude-managed-settings.json"
  cp "$ROOT/templates/container/claude/devcontainer.json" "$TMP/runtime-input/templates/container/claude/devcontainer.json"
  cp "$ROOT/templates/container/claude/claude-md-safety-boundaries.md" "$TMP/runtime-input/templates/container/claude/claude-md-safety-boundaries.md"

  run "$TMP/runtime-input/bin/devstrap" --container claude --project-dir "$TMP/input-project"
  [ "$status" -ne 0 ]
  [[ "$output" == *"container template file not found"* ]]
  [ ! -e "$TMP/input-project/.devcontainer" ]
}

@test "combined mode is all-or-nothing if the container conflicts" {
  mkdir -p "$TMP/project/.devcontainer"
  run "$ROOT/bin/devstrap" --container claude --shell nix --project-dir "$TMP/project"
  [ "$status" -ne 0 ]
  [ ! -e "$TMP/project/flake.nix" ]
}

@test "combined mode is all-or-nothing if the shell conflicts" {
  mkdir "$TMP/project"
  touch "$TMP/project/flake.lock"
  run "$ROOT/bin/devstrap" --container claude --shell nix --project-dir "$TMP/project"
  [ "$status" -ne 0 ]
  [ ! -e "$TMP/project/.devcontainer" ]
}

@test "reports all conflicts grouped by requested component" {
  mkdir -p "$TMP/project/.devcontainer"
  touch "$TMP/project/flake.nix" "$TMP/project/flake.lock"
  run "$ROOT/bin/devstrap" --container claude --shell nix --project-dir "$TMP/project"
  [ "$status" -ne 0 ]

  [[ "$output" == *"dev-container (claude):"* ]]
  [[ "$output" == *"/.devcontainer already exists"* ]]
  [[ "$output" == *"dev-shell (nix):"* ]]
  [[ "$output" == *"/flake.nix already exists"* ]]
  [[ "$output" == *"/flake.lock already exists"* ]]
  [[ "$output" == *"no files were changed"* ]]
}

@test "Codex and a Nix shell generate an isolated editor container" {
  mkdir "$TMP/codex-project"
  run "$ROOT/bin/devstrap" --container codex --shell nix --project-dir "$TMP/codex-project"
  [ "$status" -eq 0 ]

  container="$TMP/codex-project/.devcontainer"
  for file in Dockerfile codex-config.toml codex-requirements.toml devcontainer-lock.json devcontainer.json; do
    [ -f "$container/$file" ]
  done
  files=("$container/"*)
  [ "${#files[@]}" -eq 5 ]
  [ -f "$TMP/codex-project/flake.nix" ]
  [ ! -e "$TMP/codex-project/AGENTS.md" ]
  grep -q '"name": "codex-project"' "$container/devcontainer.json"
  grep -q '/workspace/codex-project' "$container/devcontainer.json"
  grep -q '"openai.chatgpt"' "$container/devcontainer.json"
  grep -q 'no-new-privileges:true' "$container/devcontainer.json"
  grep -q '"CODEX_HOME": "/home/vscode/.codex"' "$container/devcontainer.json"
  # shellcheck disable=SC2016  # Dev Containers resolves this variable.
  grep -Fq 'source=codex-config-${devcontainerId},target=/home/vscode/.codex,type=volume' "$container/devcontainer.json"
  [[ "$output" == *"Recommended: review and add the following section to the project AGENTS.md:"* ]]
  [[ "$output" == *"## Safety boundaries"* ]]
  run grep -qi 'claude' "$container/devcontainer.json" "$container/devcontainer-lock.json"
  [ "$status" -eq 1 ]
}

@test "Codex container-only preserves an existing dev shell and agent instructions" {
  mkdir "$TMP/codex-only"
  printf 'existing flake\n' > "$TMP/codex-only/flake.nix"
  printf 'existing lock\n' > "$TMP/codex-only/flake.lock"
  printf 'existing instructions\n' > "$TMP/codex-only/AGENTS.md"
  run "$ROOT/bin/devstrap" --container codex --project-dir "$TMP/codex-only"
  [ "$status" -eq 0 ]
  grep -qx 'existing flake' "$TMP/codex-only/flake.nix"
  grep -qx 'existing lock' "$TMP/codex-only/flake.lock"
  grep -qx 'existing instructions' "$TMP/codex-only/AGENTS.md"
}

@test "Codex supports the Bash shell template" {
  mkdir "$TMP/codex-bash"
  run "$ROOT/bin/devstrap" --container codex --shell bash --project-dir "$TMP/codex-bash"
  [ "$status" -eq 0 ]
  [ -f "$TMP/codex-bash/.devcontainer/codex-requirements.toml" ]
  grep -q 'bats' "$TMP/codex-bash/flake.nix"
}

@test "each missing Codex input is rejected before any component is written" {
  for missing in Dockerfile codex-config.toml codex-requirements.toml devcontainer-lock.json devcontainer.json agents-md-safety-boundaries.md; do
    runtime="$TMP/runtime-$missing"
    project="$TMP/project-$missing"
    mkdir -p "$runtime/bin" "$project"
    cp "$ROOT/bin/devstrap" "$runtime/bin/devstrap"
    cp -R "$ROOT/templates" "$runtime/templates"
    mv "$runtime/templates/container/codex/$missing" "$runtime/missing-input"

    run "$runtime/bin/devstrap" --container codex --shell nix --project-dir "$project"
    [ "$status" -ne 0 ]
    [[ "$output" == *"not found:"*"/$missing"* ]]
    [ ! -e "$project/.devcontainer" ]
    [ ! -e "$project/flake.nix" ]
  done
}

@test "Codex reports all conflicts without changing either component" {
  mkdir -p "$TMP/conflicts/.devcontainer"
  printf 'keep container\n' > "$TMP/conflicts/.devcontainer/sentinel"
  printf 'keep flake\n' > "$TMP/conflicts/flake.nix"
  printf 'keep lock\n' > "$TMP/conflicts/flake.lock"
  run "$ROOT/bin/devstrap" --container codex --shell nix --project-dir "$TMP/conflicts"
  [ "$status" -ne 0 ]
  [[ "$output" == *"dev-container (codex):"* ]]
  [[ "$output" == *"/flake.nix already exists"* ]]
  [[ "$output" == *"/flake.lock already exists"* ]]
  grep -qx 'keep container' "$TMP/conflicts/.devcontainer/sentinel"
  grep -qx 'keep flake' "$TMP/conflicts/flake.nix"
  grep -qx 'keep lock' "$TMP/conflicts/flake.lock"
}

@test "Codex writes no container when the requested shell conflicts" {
  mkdir "$TMP/shell-conflict"
  touch "$TMP/shell-conflict/flake.lock"
  run "$ROOT/bin/devstrap" --container codex --shell nix --project-dir "$TMP/shell-conflict"
  [ "$status" -ne 0 ]
  [ ! -e "$TMP/shell-conflict/.devcontainer" ]
}

@test "Codex refuses a symlink at the container path without following it" {
  mkdir "$TMP/link-project" "$TMP/external"
  printf 'keep external\n' > "$TMP/external/sentinel"
  ln -s "$TMP/external" "$TMP/link-project/.devcontainer"
  run "$ROOT/bin/devstrap" --container codex --shell nix --project-dir "$TMP/link-project"
  [ "$status" -ne 0 ]
  [ -L "$TMP/link-project/.devcontainer" ]
  [ ! -e "$TMP/link-project/flake.nix" ]
  [ ! -e "$TMP/external/Dockerfile" ]
  grep -qx 'keep external' "$TMP/external/sentinel"
}

@test "unknown container fails before generating the requested shell" {
  mkdir "$TMP/unknown-container"
  run "$ROOT/bin/devstrap" --container unknown --shell nix --project-dir "$TMP/unknown-container"
  [ "$status" -ne 0 ]
  [[ "$output" == *"unknown container template: unknown"* ]]
  [ ! -e "$TMP/unknown-container/flake.nix" ]
  [ ! -e "$TMP/unknown-container/.devcontainer" ]
}

@test "devstrap's own container stays in sync with its Codex template" {
  template="$ROOT/templates/container/codex"
  for file in Dockerfile codex-config.toml codex-requirements.toml devcontainer-lock.json; do
    cmp "$template/$file" "$ROOT/.devcontainer/$file"
  done
  sed 's/__PROJECT_NAME__/devstrap/g' "$template/devcontainer.json" > "$TMP/expected-devcontainer.json"
  cmp "$TMP/expected-devcontainer.json" "$ROOT/.devcontainer/devcontainer.json"
  [ ! -e "$ROOT/.devcontainer/claude-managed-settings.json" ]
  [ -f "$ROOT/AGENTS.md" ]
  grep -q '^@AGENTS.md$' "$ROOT/CLAUDE.md"
}
