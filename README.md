# nudnik-bot

A personal schedule and task assistant on Telegram, built on Claude Code. I tell it plans, tasks and reminders in
plain language; it keeps them as files, sends reminders on the minute, and every morning writes a short briefing of
what is overdue, what is on today and tomorrow, and what is due this week.

Modeled on [kolmanv/nudnik](https://github.com/kolmanv/nudnik), trimmed to what I use: no WhatsApp or mail yet.
It only knows what I type to it.

## How it works

```
systemd (user timers)
├─ nudnik.timer 08:00 ──► bin/nudnik briefing ──► claude -p (file tools only) ──► briefing/<date>.md ──► curl → Telegram
├─ nudnik-due.timer   ──► bin/nudnik due (every minute, no AI) ──► reminders/scheduled.tsv ──► curl → Telegram
└─ nudnik-chat.service ─► tmux "chat": Claude Code + Telegram plugin ◄──► me
                          writes tasks/, schedule/, reminders/ (the files the other two read)
```

- **Files are the database.** Tasks are `tasks/<area>/<task>/task.md`; reminders are lines in a `.tsv`. The three
  flows share nothing else, so one failing does not stop the others.
- **AI only where judgment is needed.** Claude parses language, sets priorities and writes the briefing. Timing and
  delivery are plain bash and `curl`.
- **Priorities age.** A task with a due date goes to P1 the day before and P0 on the day; one without a due date
  moves up a level after 2 days open, so nothing rots quietly. Rules live in `CLAUDE.md`.
- **Silence never means "fine".** If the briefing fails or writes nothing, a one-line failure message is sent instead.

## How it stays safe

An assistant with private data, untrusted input and a way to send data out is exposed to the "lethal trifecta".
The layers below do not depend on the model behaving:

| Layer | What it does |
|---|---|
| Fixed tool list for scheduled runs | The briefing gets `Read Write Edit Glob Grep` only; no shell, no web, no MCP servers (`--strict-mcp-config`) |
| Fixed recipient | Telegram sending is a `curl` in the script, to the chat id in my config; Claude can't choose a recipient |
| Chat limits (`chat/settings.json`) | Allowed: read this folder, edit tasks/schedule/reminders, reply on Telegram. Denied: shell, subagents, my config and secrets. Web search asks me first |
| One Telegram user | The plugin's allowlist drops messages from anyone else |
| Secrets outside the repo | Token and chat id live in `~/.config/nudnik-bot/` (mode 600, folder 700), never committed; private data folders are git-ignored |

## Setup

1. Linux with systemd (WSL2 with `systemd=true` works), then `bin/setup`: installs `curl unzip jq git tmux gh`,
   Claude Code and [Bun](https://bun.sh). Log in to `claude` once.
2. `bin/nudnik init` creates `~/.config/nudnik-bot/`. Fill in `owner.env` (name, language, timezone, briefing time,
   Telegram chat id) and `telegram.env` (`TELEGRAM_BOT_TOKEN=...` from @BotFather).
3. Telegram chat: `claude plugin install telegram@claude-plugins-official`, then disable it globally (it is enabled
   only for the chat session, by `chat/settings.json`), and create `~/.claude/channels/telegram/.env` (the token)
   and `access.json` (`{"dmPolicy": "allowlist", "allowFrom": ["<your Telegram user id>"], ...}`), both mode 600.
4. `NOTIFY=0 bin/nudnik briefing` to try a briefing without sending, then `bin/nudnik init` again to install the
   timers and start the chat.

## Use

| Command | What |
|---|---|
| `bin/nudnik briefing` | write `briefing/<date>.md` and send it (`NOTIFY=0` to skip sending) |
| `bin/nudnik due` | send due reminders (run every minute by the timer) |
| `bin/nudnik chat` | start the Telegram chat session in tmux `chat` (normally started by systemd) |
| `bin/nudnik send <file>` | send a text file to my Telegram chat |
| `tests/due.sh` | sandbox tests for reminders (fake `curl`, nothing sent) |
| `journalctl --user -u nudnik` | logs of the scheduled runs |

## Files

- `bin/nudnik`: the whole engine (briefing, due, chat, send, init)
- `CLAUDE.md`: the rules every Claude run follows (task format, priorities, deadlines, aging, reminders, safety)
- `prompts/briefing.md`: the morning prompt
- `chat/settings.json`: what the chat may do (allow / deny / ask)
- `owner.env.example`: template for the private config
- `tests/due.sh`: reminder tests (due vs future, retry on failure, race with the chat, crash recovery, messy input)
- Outputs (git-ignored): `tasks/`, `schedule/`, `reminders/`, `briefing/`, `state/`

## Next

Read-only Google Calendar and Gmail ([google_workspace_mcp](https://github.com/taylorwilsdon/google_workspace_mcp)),
voice notes through speech to text, and a move from my laptop to an always-on VM.
