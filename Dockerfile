# Claude Code sandbox: CLI, a real Chromium that Claude can drive, and the
# usual development tools. Claude installs anything else it needs at run time.
FROM node:24-trixie

ARG CLAUDE_CODE_VERSION=latest
ARG PLAYWRIGHT_MCP_VERSION=0.0.88

RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      bash-completion ca-certificates curl dnsutils fd-find ffmpeg gh git \
      git-lfs htop iputils-ping jq less lsof nano openssh-client pipx procps \
      python3 python3-dev python3-pip python3-venv ripgrep rsync sqlite3 sudo \
      tmux tzdata unzip vim-tiny wget zip \
      chromium fonts-liberation fonts-noto-cjk fonts-noto-color-emoji \
      novnc openbox supervisor tigervnc-standalone-server tigervnc-tools \
      websockify \
 && rm -rf /var/lib/apt/lists/*

# Claude Code refuses to skip permission prompts as root, and the browser
# should not run as root either, so everything runs as this user.
RUN usermod --login claude --home /home/claude --move-home node \
 && groupmod --new-name claude node \
 && echo 'claude ALL=(ALL) NOPASSWD:ALL' > /etc/sudoers.d/claude \
 && chmod 0440 /etc/sudoers.d/claude

RUN npm install -g \
      "@anthropic-ai/claude-code@${CLAUDE_CODE_VERSION}" \
      "@playwright/mcp@${PLAYWRIGHT_MCP_VERSION}" \
 && npm cache clean --force \
 && claude --version

COPY docker/bin/ /usr/local/bin/
COPY docker/supervisord.conf /etc/supervisor/sandbox.conf
COPY docker/CLAUDE.md /etc/claude-code/CLAUDE.md
COPY docker/tmux.conf /etc/tmux.conf

# Remember which packages ship in the image, then start recording the ones
# that get added later (see sandbox-apt).
RUN chmod 0755 /usr/local/bin/sandbox-* \
 && mkdir -p /usr/local/share/sandbox \
 && apt-mark showmanual | sort > /usr/local/share/sandbox/apt-base.txt \
 && printf '%s\n' \
      'DPkg::Post-Invoke { "/usr/local/bin/sandbox-apt record || true"; };' \
      'DPkg::Lock::Timeout "600";' \
      > /etc/apt/apt.conf.d/90sandbox \
 && git config --system credential.https://github.com.helper '!gh auth git-credential' \
 && install -d -o claude -g claude /home/claude/workspace

# User-level installs (npm -g, pip, pipx) land in the persistent home volume.
# Claude Code itself is updated by rebuilding the image.
ENV PATH=/home/claude/.local/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin \
    NPM_CONFIG_PREFIX=/home/claude/.local \
    PIP_BREAK_SYSTEM_PACKAGES=1 \
    DISABLE_AUTOUPDATER=1 \
    DISPLAY=:99 \
    LANG=C.UTF-8 \
    SHELL=/bin/bash

USER claude
WORKDIR /home/claude/workspace
VOLUME /home/claude
EXPOSE 6080

HEALTHCHECK --interval=15s --timeout=5s --start-period=60s --retries=4 \
  CMD curl -fsS -o /dev/null http://127.0.0.1:9222/json/version \
   && curl -fsS -o /dev/null http://127.0.0.1:6080/vnc.html

ENTRYPOINT ["sandbox-entrypoint"]
