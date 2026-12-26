# This machine

You are in a Docker sandbox on the user's server. It exists so that you can set
up whatever environment the work needs.

- You are the user `claude` with passwordless `sudo`. Install what a task needs.
- `/home/claude` is a persistent volume. Keep projects in `~/workspace`.
  Everything outside `/home/claude` is replaced on each deploy.
- `sudo apt-get update && sudo apt-get install -y <package>`: packages from
  Debian's own repositories are recorded and reinstalled after a deploy.
- `npm install -g`, `pip install` and `pipx install` go to `~/.local` and persist.
  Do not use `sudo` with them.
- For any other change outside the home directory (an extra apt repository, a
  file in `/etc`, a tool in `/opt`), also add the commands to
  `~/.config/sandbox/setup.sh`. It runs with bash at every container start, so
  make each step safe to run again.
- There is no systemd. Run long-lived processes in `tmux` or in the background.
- Docker is not available in here, on purpose.
- The `browser` MCP tools drive a Chromium that is already running. The user can
  watch it and use it at the same time, so ask them to sign in there when a
  site needs a login. Only one profile exists: sessions share its tabs.
