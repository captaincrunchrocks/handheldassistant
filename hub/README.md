# Hub — shared data for the phone, the display and Claude

One small Python service, usually on the Raspberry Pi 4B. It holds the single copy of
your tasks, events, meeting notes and screen pins (SQLite), and opens two doors:

| Door | Who uses it | What for |
|---|---|---|
| `/api/...` (REST, bearer token) | the iPhone app | send transcripts, sync tasks/events, fetch the display's Today screen |
| `/mcp` (MCP, Streamable HTTP, bearer key) | Claude, as a **custom connector** | read and change the same data from any Claude chat, and pin notes to the e-ink screen |

```
 remote ──BLE──▶ EE04 display ──BLE──▶ iPhone app ──HTTPS──▶ hub (Pi)  ◀──MCP── Claude
                     ▲                    │  speech-to-text       │ SQLite
                     └──── Today screen ◀─┘◀───── /api/screen ────┘ Claude API: transcript → tasks
```

## Two directions of sharing

**Device → Claude.** A push-to-talk clip or a meeting is transcribed, sent to
`/api/transcript`, and one Claude API call turns it into tasks, events and (for a
meeting) a summary and decisions (`extract.py`). They land in SQLite. In any Claude
chat with the connector on, you can then ask "what did we decide in this morning's
meeting?" or "what's due this week?" and Claude reads them with `list_meetings`,
`get_meeting`, `list_tasks` and so on.

**Claude → screen.** In a chat, Claude can `add_task`, `add_event`, or
`pin_to_screen("Flight moved to 18:40")`. The phone app polls `/api/sync` and
`/api/screen` and pushes the Today screen to the EE04 over BLE, so the note shows up
on the display. `get_screen` shows Claude exactly what the display shows.

## MCP tools

| Tool | Kind |
|---|---|
| `list_tasks`, `list_events`, `list_meetings`, `get_meeting`, `search`, `get_screen` | read only |
| `add_task`, `update_task`, `complete_task`, `add_event`, `update_event`, `pin_to_screen`, `accept_action_item` | write |
| `delete_task`, `delete_event`, `unpin` | delete (marked destructive, so Claude asks first) |

Meeting action items are **suggestions**: the hub stores them on the meeting and they
become tasks only when accepted, with the app's *Add* button
(`POST /api/meetings/{id}/items/{index}` with `{"accept": true}`, or `false` to undo) or by
asking Claude (`accept_action_item`). `GET /health` also reports `connector: true` once
`HUB_PUBLIC_HOST` is set; the app shows that on its Device tab.

## Install on the Raspberry Pi

On the Pi, as your normal user (32-bit or 64-bit Raspberry Pi OS):

```bash
git clone -b claude/ee04-restart https://github.com/captaincrunchrocks/handheldassistant.git ~/handheldassistant
HUB_TZ=Africa/Cairo bash ~/handheldassistant/hub/install.sh
```

`install.sh` installs the hub as a service that starts with the Pi, makes two random keys, and gives the
hub a public HTTPS address with [Tailscale Funnel](https://tailscale.com/docs/features/tailscale-funnel)
(free account, no router changes). It ends by printing what to enter in the phone page and in Claude.
Only the hub is shared, not the Pi's other pages. The Pi's name becomes part of a public address.

- **Phone page** (Bluefy): Device → Hub → the address and token.
- **Claude**: [Connectors](https://claude.ai/customize/connectors) → Add custom connector → `https://<address>/mcp`,
  sign-in method **API key**, sent as **Authorization: Bearer**.

| To | Run on the Pi |
|---|---|
| Update, or see the keys again | `git -C ~/handheldassistant pull && bash ~/handheldassistant/hub/install.sh` |
| Read the log | `sudo journalctl -u handheld-hub -n 50` |
| Back up the data | `sudo cp /var/lib/handheld-hub/hub.db ~/hub-backup.db` with the service stopped |
| Take it off the internet | `sudo tailscale funnel --https=443 off` |
| Make new keys | delete the `HUB_TOKEN` and `HUB_MCP_SECRET` lines in `/etc/handheld-hub.env`, then run the installer |

**Security.** `/api` needs `HUB_TOKEN` and `/mcp` needs `HUB_MCP_SECRET`, both as `Authorization: Bearer`. Anyone who
has a key can read and change your lists, so keep them out of the repo and out of screenshots. The service runs as
its own user and can write only its database.

On a PC, for development: `pip install -r requirements.txt`, set `HUB_TOKEN` and `HUB_MCP_SECRET`, `python app.py`.

## Turning speech into tasks (optional, paid)

`extract.py` calls the Claude API, which needs a Claude Console account; a claude.ai plan doesn't include it. Without
one, tasks, events and pins still work from the phone and from Claude. It uses `claude-opus-5-6` with adaptive
thinking, effort `medium`, structured output and server-side refusal fallbacks. That model needs the standard 30-day
data retention; under zero data retention set `HUB_MODEL=claude-opus-5-5`. Put `ANTHROPIC_API_KEY=...` in
`/etc/handheld-hub.env`; the installer keeps it.

## Speech-to-text

The phone can transcribe on the device and send text (preferred), or send a WAV to
`/api/audio` and let the hub transcribe with faster-whisper (`stt.py`, optional
install; it has no build for 32-bit Raspberry Pi OS). **Egyptian Arabic accuracy is not proven for either path** — bench
Stage 16 records 10 real clips (English, Arabic, mixed) and compares them before the
app commits to one.

## Files

| File | |
|---|---|
| `install.sh` | installs or updates it on a Raspberry Pi |
| `app.py` | REST routes + MCP tools, one Starlette app |
| `store.py` | SQLite schema, revision-numbered sync, queries |
| `extract.py` | Claude API call: transcript → tasks / events / meeting notes |
| `stt.py` | optional faster-whisper transcription |
| `test_hub.py` | offline test (no Claude call): REST, MCP tool list, pin → screen |
