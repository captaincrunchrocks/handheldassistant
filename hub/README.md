# Hub — shared data for the phone, the display and Claude

One small Python service, usually on the Raspberry Pi 4B. It holds the single copy of
your tasks, events, meeting notes and screen pins (SQLite), and opens two doors:

| Door | Who uses it | What for |
|---|---|---|
| `/api/...` (REST, bearer token) | the iPhone app | send transcripts, sync tasks/events, fetch the display's Today screen |
| `/mcp/<secret>` (MCP, Streamable HTTP) | Claude, as a **custom connector** | read and change the same data from any Claude chat, and pin notes to the e-ink screen |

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

## Run it

```bash
cd hub
python3 -m venv .venv && . .venv/bin/activate
pip install -r requirements.txt
export HUB_TOKEN=$(python3 -c "import secrets;print(secrets.token_urlsafe(24))")
export HUB_MCP_SECRET=$(python3 -c "import secrets;print(secrets.token_urlsafe(32))")
export HUB_TZ=Africa/Cairo          # your time zone; dates are resolved in it
ant auth login   # or set ANTHROPIC_API_KEY, ant CLI: https://platform.claude.com/docs/en/cli-sdks-libraries/cli/quickstart
python app.py                       # http://0.0.0.0:8787 ; check /health
```

Keep `HUB_TOKEN` and `HUB_MCP_SECRET` in a file only you can read (e.g. a systemd
`EnvironmentFile` with mode 600), never in the repo.

Model: `extract.py` uses `claude-opus-5-6` with adaptive thinking, effort `medium`,
structured JSON output and server-side refusal fallbacks (`fallbacks: "default"`).
Claude Opus 5.6 needs your Claude Console organization to keep the standard 30-day
data retention; under zero data retention set `HUB_MODEL=claude-opus-5-5`.
Each call is one transcript plus a short list of open tasks, so cost per clip is small;
a one-hour meeting transcript is roughly 10k words, still a single call.

## Making it reachable by Claude

claude.ai calls a custom connector **from Anthropic's servers**, so the hub needs a
public **HTTPS** address — a Pi on your home Wi-Fi is not reachable as-is. Options:

1. **Cloudflare Tunnel** (free, no port forwarding): `cloudflared tunnel` to
   `http://localhost:8787`, giving `https://hub.<your-domain>`.
2. **Tailscale Funnel**: publishes the Pi at `https://<pi>.<tailnet>.ts.net`.
3. A small cloud VM running the same code.

Then set `HUB_PUBLIC_HOST=hub.<your-domain>` (DNS-rebinding protection only accepts
that host), restart, and in claude.ai go to **Settings → Connectors → Add custom
connector** and paste `https://hub.<your-domain>/mcp/<HUB_MCP_SECRET>`.

**Security, read this.** This draft protects the MCP door only with the unguessable
path (a "capability URL"). Anyone who gets that URL can read and change your lists.
That is acceptable for a personal bench draft, not for long-term use. Before relying
on it, add OAuth (the MCP SDK's `auth=` / `token_verifier=` options on `MCPServer`)
or put the tunnel behind an access policy that still lets Anthropic's connector
reach it. Rotate the secret if it leaks. The REST door uses `HUB_TOKEN`.

## Speech-to-text

The phone can transcribe on the device and send text (preferred), or send a WAV to
`/api/audio` and let the hub transcribe with faster-whisper (`stt.py`, optional
install). **Egyptian Arabic accuracy is not proven for either path** — bench
Stage 16 records 10 real clips (English, Arabic, mixed) and compares them before the
app commits to one.

## Files

| File | |
|---|---|
| `app.py` | REST routes + MCP tools, one Starlette app |
| `store.py` | SQLite schema, revision-numbered sync, queries |
| `extract.py` | Claude API call: transcript → tasks / events / meeting notes |
| `stt.py` | optional faster-whisper transcription |
| `test_hub.py` | offline test (no Claude call): REST, MCP tool list, pin → screen |
