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

## Notes stay out of it

A recording made with the Notes page's button, or a clip that starts with "note" or "ملاحظة" (also "add a note", نوت,
ملحوظة), is written down as it was said, in its own table. It goes
to the speech-to-text service, makes no tasks, and no connector tool can read it. The one thing Claude gets is a note
longer than two lines (75 characters): one API call returns the two-line version that is shown. The full text is kept. Notes have their
own page on the phone and on the display, and can be typed there too.

## Putting a recording somewhere else

Under each finished recording the phone has Tasks, Calendar and Notes (`POST /api/clips/{id}/to`). The hub puts it there
and takes back what it had become before, except tasks that are done and a meeting's own notes. Titles, notes and
meeting summaries are kept to two lines everywhere.

## Choosing what is on the display

`web/manage.html`, next to the phone page, works in any browser: address and token once, then it lists the tasks and
notes that are on the display and those that are not, and adds, edits, finishes and deletes them. "Take off" sets
`hidden` on a task or note (`PATCH /api/tasks/{id}` or `/api/notes/{id}`). It stays in the list, Claude still sees a
hidden task, and Claude's edits don't bring it back. The display itself changes when the phone page is next connected to it.

## Sync with Claude, on demand

The button on the phone's Today page (`POST /api/claude/sync`) starts one scheduled task of yours at claude.ai, which
then writes to the hub through the connector. Set it up once with `bash hub/keys.sh sync`: it asks for the Fire URL and token of
that task's [API trigger](https://code.claude.com/docs/en/routines#add-an-api-trigger). The token can only start that task and
stays on the Pi. The hub starts it at most once every 2 minutes; every run counts against your Claude plan.

## Two directions of sharing

**Device → Claude.** Any other push-to-talk clip or a meeting goes from the phone to the hub
(`/api/clips`), is transcribed there, and one Claude API call turns it into tasks, events and (for a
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

Two services do this, each with its own key and its own bill. Without them, tasks, events and pins still work from
the phone and from Claude, and recordings wait on the hub.

| Step | Service | Price (checked 26 Dec 2026) |
|---|---|---|
| Speech to text (`stt.py`) | OpenAI `gpt-transcribe`, told to expect Arabic and English mixed | $0.0045 a minute, $0.27 an hour |
| Text to tasks (`extract.py`) | Claude API, needs a Claude Console account (a claude.ai plan doesn't include it) | $4 per million tokens in, $20 out |

```bash
bash ~/handheldassistant/hub/keys.sh
```

It asks for both keys without showing them and stores them in `/etc/handheld-hub.env`, which only root can read.

**Privacy.** Recordings go to OpenAI and the text goes to Anthropic. OpenAI
[states](https://developers.openai.com/api/docs/guides/your-data) that this endpoint keeps no audio and that API data
isn't used for training unless you opt in. Tell people before you record them.

**Accuracy on Egyptian Arabic mixed with English is not proven yet.** Compare a few real clips with what you said.
Another service with the same request format can be used with `STT_URL` and `STT_MODEL`
(for example `https://api.groq.com/openai/v1` and `whisper-large-v3`), `STT_LANGUAGES` changes the language hints.
Running it on the Pi itself was tried with Whisper: the size that understood the test clips needs about 1.8 GB of
memory, and the smaller ones got them badly wrong. On a 64-bit computer without `STT_KEY`, `stt.py` uses
faster-whisper if it is installed.

`extract.py` uses `claude-opus-5-6` with adaptive thinking, effort `medium`, structured output and server-side refusal
fallbacks. That model needs the standard 30-day data retention; under zero data retention set
`HUB_MODEL=claude-opus-5-5`.

## Away from home

The hub stays at home and the phone reaches it over mobile data.

- **No signal:** the phone page shows its last copy of the lists, keeps changes in a queue and sends them when the hub
  answers again. If the same item was changed in two places, the last change to arrive wins.
- **Recordings** go up by themselves in parts of about a minute (about 0.5 MB each; an hour is about 30 MB). After a
  lost signal only the missing parts are sent.
- The hub then works alone (`clips.py`): it retries failed steps for about 6 hours, survives a restart, and never pays
  for the same speech twice unless a request was cut off midway. "Tomorrow" counts from when it was said.
- The audio is deleted from the hub when its tasks are made. The phone keeps its copy until you delete it.
- Opening the page after Bluefy closed it needs a signal. Leaving it open doesn't.

## Files

| File | |
|---|---|
| `install.sh` | installs or updates it on a Raspberry Pi |
| `app.py` | REST routes + MCP tools, one Starlette app |
| `store.py` | SQLite schema, revision-numbered sync, queries |
| `extract.py` | Claude API call: transcript → tasks / events / meeting notes |
| `keys.sh` | adds or changes the two paid keys |
| `clips.py` | recordings from the phone: collects the parts, then text, then tasks |
| `stt.py` | speech to text, online or with faster-whisper |
| `test_hub.py` | offline test (no Claude call): REST, MCP tool list, pin → screen |
