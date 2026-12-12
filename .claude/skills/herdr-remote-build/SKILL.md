---
name: herdr-remote-build
description: >-
  Run and monitor a long job (build, test suite, release or upload script, anything that
  needs an unlocked login keychain) in a persistent `hc` (herdr-core) terminal on a remote
  Mac over SSH, so it survives the SSH call and the local terminal closing. Use when the
  user wants to build or release on a remote machine "through herdr" or `hc`, or wants an
  agent to start and watch a remote job such as `ship.sh beta` on the Mac mini.
---

# Remote jobs through an `hc` terminal

`hc` (herdr-core, at `~/.local/bin/hc`) replaced `herdr`. It keeps a named terminal running
on the remote machine. A job started in one:

- **outlives the SSH call that started it**, so closing the local terminal does not kill it
  midway;
- **can be read from any later SSH call** with `hc read <name>`;
- **can be attached to** by the owner, who types a keychain password there if the job asks.

Every `hc` command below runs **on the remote machine** over SSH. A non-interactive SSH
login does not put `~/.local/bin` or Homebrew on PATH, so set it first in each call.

Placeholders: `<host>` is the SSH target, `<repo>` the project path on the remote, `<name>`
the terminal's name, `<job>` the command to run. For CALarm the exact ship command is in
AGENTS.md § Owner's setup (`<host>` = `macmini-remote`, `<name>` = `calarm-ship`).

## Commands

| Command | Does |
|---|---|
| `hc run --bg --no-parent --outlive-parent --name <name> --cwd <dir> -- <cmd>` | Start `<cmd>` in a persistent terminal that outlives the SSH call |
| `hc read <name>` | Print the terminal's output |
| `hc attach <name>` | Attach interactively (needs `ssh -t`); `ctrl+\` detaches |
| `hc rm <name>` | Remove the terminal |

These are the only `hc` commands and flags this repo has verified. Do not guess others;
check `hc --help` on the remote first.

## Hard rules

- **Never type, store or pipe the owner's password.** If the keychain is locked, the job
  prompts inside the terminal and the owner types it there via `hc attach`.
- **Never remove or reuse a terminal you did not create.** Use your own `<name>`.
- **Never start a second run while one is going.** Check first:
  `ssh <host> 'pgrep -f "<job>"'`. `hc rm <name>` before reusing a name only once the
  previous run has stopped.
- **Verify the outcome at its source** (App Store Connect, the artifact it built), not from
  the job's last line of output.

## 1. Start the job

```bash
ssh <host> 'export PATH=$HOME/.local/bin:/opt/homebrew/bin:$PATH; hc rm <name>; hc run --bg --no-parent --outlive-parent --name <name> --cwd <repo> -- env SSH_CONNECTION= SSH_CLIENT= SSH_TTY= <job>'
```

**Why clear the SSH variables:** a job started from an SSH call inherits `SSH_CONNECTION`.
`scripts/ship.sh` reads that as "remote session, always unlock the keychain", which prompts
for a password every run. Cleared, it unlocks only when the keychain is actually locked.
For another script, read its check before clearing them.

## 2. If the keychain is locked

The job prompts in the terminal and waits. The owner types the password:

```bash
ssh -t <host> '~/.local/bin/hc attach <name>'   # ctrl+\ detaches
```

Tell the owner this command; do not run it for them.

## 3. Monitor it

Poll rather than holding a long SSH session open:

```bash
for i in $(seq 1 90); do
  out=$(ssh -o ConnectTimeout=10 -o BatchMode=yes <host> \
    'export PATH=$HOME/.local/bin:$PATH;
     pgrep -f "<job>" >/dev/null && echo RUNNING || echo STOPPED;
     hc read <name> | grep -E "<progress-or-error-pattern>" | tail -4')
  echo "[$(date +%H:%M)] $(echo "$out" | tr "\n" " ")"
  echo "$out" | grep -q STOPPED && break
  sleep 60
done
```

- **If the job writes its own log file, grep that instead.** `ship.sh` writes a timed log to
  `<repo>/build/logs/`; a verbose tool can push progress out of the terminal's output fast.
- **`pgrep` is the authority on whether it is still running**, not the absence of output.

When it stops, read the tail (`hc read <name> | tail -60`) and report the real outcome.

## Finishing a failed run by hand

If a late step fails (a network timeout, say), resume just that part; for CALarm that is
`ship.sh finish <build>`, started the same way as step 1. **Target the exact artifact by its
version or build number, never "latest" and never an ID an earlier step printed.** App Store
Connect processes uploads asynchronously, so "latest" can still be the *previous* build, and
a check against the wrong ID will pass. Confirm the new build at the source before recording
success.

## Traps

- **Quoting is two shells deep** (local → SSH → remote shell). Keep the remote command in
  single quotes locally, and pass the job after `--` rather than as one quoted string.
- **External-drive reads hang with `Interrupted system call` (macOS).** If `stat` works
  but reading files blocks, and the kernel log shows
  `watchdog expired for approval entry … kTCCServiceSystemPolicyRemovableVolumes`,
  `sandboxd` is wedged. The owner runs `sudo kill -9 $(pgrep -x sandboxd)`; launchd
  restarts it. Plain `killall` may not stop it. Check with
  `log show --last 5m --predicate 'eventMessage CONTAINS "watchdog expired for approval"'`.
