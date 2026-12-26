# Claude Code sandbox for a VPS

A Docker container with Claude Code and a real browser. Claude has `sudo` inside
it, so it can install whatever a task needs, and those installs survive deploys.
Each push to the default branch builds the image, tests it, publishes it to
GitHub's registry and deploys it to your VPS.

## Set it up

### 1. Prepare the VPS

You need a 64-bit Intel/AMD server with at least 4 GB of memory and about 15 GB of free disk.
Install [Docker Engine](https://docs.docker.com/engine/install/), then let your
SSH user run it:

```bash
sudo usermod -aG docker "$USER"   # then log out and in again
```

### 2. Create a deploy key

On your own computer:

```bash
ssh-keygen -t ed25519 -N "" -f vps_deploy -C github-deploy
ssh-copy-id -i vps_deploy.pub USER@HOST
ssh-keyscan HOST          # prints the value for VPS_HOST_KEY; add -p PORT if it is not 22
```

### 3. Add the secrets

In the repository: **Settings → Secrets and variables → Actions → Secrets**.

| Secret | Needed | Value |
| - | - | - |
| `VPS_HOST` | yes | Server IP address or name |
| `VPS_USER` | yes | SSH user from step 1 |
| `VPS_SSH_KEY` | yes | Whole content of the private key file `vps_deploy` |
| `VPS_HOST_KEY` | recommended | Output of `ssh-keyscan`. Without it, the server's identity is not checked |
| `VPS_PORT` | no | SSH port, if it is not 22 |
| `CLAUDE_CODE_OAUTH_TOKEN` | no | Token from `claude setup-token`, to use your Claude subscription |
| `ANTHROPIC_API_KEY` | no | API key, to pay per use instead. If both are set, this one wins |
| `VNC_PASSWORD` | no | Password for the live browser view, 6 to 8 characters. Otherwise one is generated |
| `SANDBOX_GH_TOKEN` | no | GitHub token for `git` and `gh` in the sandbox. Limit it to the repositories you need |

You can leave out both Claude credentials and sign in once inside the sandbox.

Optional settings go in the **Variables** tab: `SANDBOX_MEMORY` (default `4g`),
`TZ` (such as `Asia/Kolkata`), `LIVE_VIEW_PORT` (default `6080`),
`CLAUDE_CODE_VERSION` (to stay on one version), and `BUILD_RUNNER`
(`ubuntu-24.04-arm` for an ARM server).

### 4. Deploy

**Actions → Build and deploy → Run workflow.** After that, each push deploys.

## Use it

Open the sandbox and start Claude:

```bash
ssh -t USER@HOST claude-sandbox/enter
claude
```

It opens in `tmux`, so work continues if your connection drops. Run the same
command to come back, or press `Ctrl+b` then `d` to leave. For a second session,
add a name: `claude-sandbox/enter other`.

**Watch or use the browser.** Claude's browser runs on a virtual screen that you
can open, for example to sign in to a site for Claude:

```bash
ssh -L 6080:127.0.0.1:6080 USER@HOST
```

Then open <http://localhost:6080/vnc.html>. If you did not set a password, this
prints it:

```bash
ssh USER@HOST docker exec claude-sandbox cat /home/claude/.config/sandbox/vnc-password
```

## What is kept

| Kept across deploys | Replaced on each deploy |
| - | - |
| Everything in `/home/claude`: projects, Claude login and history, browser logins, `npm -g` and `pip` installs | Everything else in the container |
| `apt` packages from Debian, which are recorded and reinstalled | Running processes, including open Claude sessions |

For other system changes, put the commands in `~/.config/sandbox/setup.sh` in the
sandbox. It runs at every start. Claude is told about all of this.

A deploy only restarts the sandbox when the image or its settings changed. If the
new container is not healthy, the previous image is started again.

**Update Claude Code, Chromium and Debian** with **Run workflow**. A push alone
updates Claude Code but reuses cached system packages.

## Security

- The container is the boundary. It gets no access to Docker or the server's
  files, but it has open internet access. Claude can read any token you give it.
- Chromium's internal sandbox is off, because Docker blocks what it needs.
- Claude asks before it acts, as usual. To skip that, start it with
  `claude --dangerously-skip-permissions`, knowing that a malicious page or
  repository could then use anything in the sandbox.
- The browser view listens only on the server's `127.0.0.1`. Keep it that way
  and use the SSH tunnel.
- `VPS_USER` can use Docker, which is equal to root on the server. Protect the
  deploy key accordingly.

## Try it on your computer

```bash
docker compose up -d --build
docker exec -it claude-sandbox tmux new-session -A -s main
```

`docker compose down -v` deletes the container **and everything in its home**.
