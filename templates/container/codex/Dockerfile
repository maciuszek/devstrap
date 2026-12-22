FROM mcr.microsoft.com/devcontainers/base:ubuntu

RUN install -d -m 0755 /etc/codex \
    && install -d -m 0700 -o vscode -g vscode /home/vscode/.codex

COPY --chown=root:root codex-config.toml /etc/codex/config.toml
COPY --chown=root:root codex-requirements.toml /etc/codex/requirements.toml

RUN chmod 0444 /etc/codex/config.toml /etc/codex/requirements.toml
