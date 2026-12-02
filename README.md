# nudnik-bot

My daily schedule and task bot on Telegram, running on Claude Code. I write to it in plain language ("remind me at
17:00 to call mom", "add a task: send the CV, due Wednesday"); it files tasks and reminders, sends each reminder on
its minute, and every morning sends a short briefing in Hebrew: what is overdue, what is on today and tomorrow, and
what is due this week.

It knows only what I tell it: no mail, calendar or messaging access.

## How it works

```
systemd user units
├─ nudnik.timer (BRIEFING_TIME) ─► bin/nudnik briefing ─► claude -p, file tools only ─► briefing/<date>.md ─► curl → Telegram
├─ nudnik-due.timer (every minute) ─► bin/nudnik due ─► reminders/scheduled.tsv ─► curl → Telegram   (no AI)
└─ nudnik-chat.service (at boot) ─► tmux "chat": Claude Code + Telegram plugin ◄──► me
                                     writes tasks/, schedule/, reminders/
```

- **Three flows, shared files.** The chat writes; the briefing and the reminder loop read. If the chat is down,
  reminders and the briefing still go out.
- **Reminders without AI.** A reminder is one line, `YYYY-MM-DD HH:MM<TAB>text`. Every minute `due` claims the file
  with an atomic `mv`, sends what is due, moves sent lines to `reminders/done.tsv`, and appends the rest back, so a
  reminder the chat adds mid-run is never lost. A failed send stays for the next minute.
- **The briefing is a file.** Claude writes `briefing/<date>.md`; the script checks it is not empty and sends it. If
  the run fails or writes nothing, a one-line failure message goes out instead.
- **Missed runs catch up.** The briefing timer is `Persistent`, so a laptop that slept through `BRIEFING_TIME`
  sends it on wake.

## Tasks and priorities

A task is `tasks/<area>/<task>/task.md` (areas: bot, jobs, home, family, health, money) with `title`, `pri`,
`since`, `status` and an optional `due`.

| Pri | Meaning |
|---|---|
| P0 | today |
| P1 | someone is waiting on me |
| P2 | this week |
| P3 | someday |

**Deadlines beat aging.** A task due tomorrow is at least P1; due today is P0 and leads the briefing. Only a task
**without** a due date ages: open more than 2 days, it moves up one level (never to P0). A task closes only with
evidence ("done" from me counts) and its folder is never deleted.

## The briefing

Plain text, one line per item, readable in under a minute. Sections, empty ones left out:

1. A first line: date, weekday and a one-line summary.
2. **Overdue**: past their due date, or undated and open more than 7 days, with their age.
3. **Today**: events and reminders with times, then P0 tasks.
4. **Tomorrow**: what to prepare for.
5. **This week**: P1 and P2 tasks.
6. **Anytime**: only on an empty day, 1–2 undated tasks that fit any day.

## Safety

| Layer | What it does |
|---|---|
| Briefing tools | `Read Write Edit Glob Grep` only; Bash, web and subagents disallowed; no MCP servers (`--strict-mcp-config`) |
| Fixed recipient | Telegram sends are a `curl` in `bin/nudnik` to the chat id in my config; Claude never picks a recipient |
| Chat permissions (`chat/settings.json`) | Allow: read the repo, edit `tasks/`, `schedule/`, `reminders/`, reply on Telegram. Deny: Bash, subagents, cron, `~/.config` and other secrets. Ask: web search and fetch |
| One Telegram user | The plugin's allowlist drops messages from anyone else |
| Secrets outside the repo | `~/.config/nudnik-bot/` (folder 700, files 600); `tasks/`, `reminders/`, `briefing/` and friends are git-ignored |

## Setup

Runs on Linux with systemd; I run it in WSL2 (`systemd=true` in `/etc/wsl.conf`).

1. `bin/setup`: installs `curl unzip jq git tmux gh`, Claude Code and Bun (idempotent: skips what is there). Run
   `claude` once to log in.
2. `bin/nudnik init` creates `~/.config/nudnik-bot/`. Fill in `owner.env` (`OWNER_NAME`, `BRIEFING_LANG`,
   `TZ_NAME`, `BRIEFING_TIME`, `TELEGRAM_CHAT_ID`) and `telegram.env` (`TELEGRAM_BOT_TOKEN=` from @BotFather).
3. Telegram plugin: `claude plugin install telegram@claude-plugins-official`, then disable it globally
   (`chat/settings.json` enables it for the chat only). Put the token in `~/.claude/channels/telegram/.env` and your
   user id in `access.json` (`"dmPolicy": "allowlist"`), both mode 600.
4. `NOTIFY=0 bin/nudnik briefing` to try a briefing without sending, then `bin/nudnik init` again: it enables
   lingering and writes and starts the three units.

Changing `BRIEFING_TIME` takes effect after `bin/nudnik init`.

## Use

| Command | What |
|---|---|
| `bin/nudnik briefing` | write and send today's briefing (`NOTIFY=0` skips sending) |
| `bin/nudnik due` | send due reminders (the timer runs it every minute) |
| `bin/nudnik chat` | start the chat session in tmux `chat` (`tmux attach -t chat` to look, `Ctrl+b d` to leave) |
| `bin/nudnik send <file>` | send a text file to my Telegram |
| `tests/due.sh` | reminder tests in a sandbox with a fake `curl`: nothing is sent |
| `systemctl --user list-timers 'nudnik*'` | next and last runs |
| `journalctl --user -u nudnik` | briefing logs |

## Files

- `bin/nudnik`: the engine (`briefing`, `due`, `chat`, `send`, `init`)
- `bin/setup`: machine setup
- `CLAUDE.md`: rules for every Claude run (tasks, priorities, schedule, reminders, safety)
- `prompts/briefing.md`: the morning prompt
- `chat/settings.json`: chat permissions
- `owner.env.example`: config template
- `tests/due.sh`: due vs future, retry on failure, race with the chat, crash recovery, messy input

Structure inspired by [kolmanv/nudnik](https://github.com/kolmanv/nudnik).

## Privacy

nudnik-bot is a personal assistant that one owner runs on their own machine, for themselves only. When the owner
connects Google, it gets **read-only** access to Gmail and Calendar, used only to write the owner's own briefings and
task lists and to answer the owner in their own Telegram chat. Data read from Google stays on the owner's machine and
in the owner's Claude sessions. It is not sold, shared with anyone else, or used for advertising. The owner can revoke
access at any time at https://myaccount.google.com/permissions.
