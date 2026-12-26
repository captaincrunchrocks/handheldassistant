"""Handheld Assistant hub: one service, two doors.

  /api/...            REST for the iPhone app (bearer token HUB_TOKEN)
  /mcp                MCP server (bearer key HUB_MCP_SECRET): add it in claude.ai as a custom connector, so
                      Claude can read and change the same tasks, events and
                      meeting notes, and pin messages to the e-ink screen

Runs on the Raspberry Pi 4B (or any PC). Data lives in one SQLite file.

    pip install -r requirements.txt
    export HUB_TOKEN=... HUB_MCP_SECRET=... HUB_TZ=Area/City
    ant auth login   # or set ANTHROPIC_API_KEY
    python app.py    # listens on 127.0.0.1:8787 (HUB_BIND=0.0.0.0 for the whole network)

install.sh does all of this on a Raspberry Pi, with a public HTTPS address. See README.md.
"""
from __future__ import annotations

import hmac
import os
import re
import tempfile
from datetime import datetime, timedelta
from zoneinfo import ZoneInfo

from mcp.server.mcpserver import MCPServer
from mcp.server.transport_security import TransportSecuritySettings
from mcp.types import ToolAnnotations
from starlette.concurrency import run_in_threadpool
from starlette.middleware.cors import CORSMiddleware
from starlette.requests import Request
from starlette.responses import JSONResponse

import extract as ex
import stt
from clips import Clips
from store import Store, now_utc

TZ = os.environ.get("HUB_TZ", "UTC")
TOKEN = os.environ.get("HUB_TOKEN", "")
MCP_SECRET = os.environ.get("HUB_MCP_SECRET", "")
PUBLIC_HOST = os.environ.get("HUB_PUBLIC_HOST", "")          # e.g. hub.example.com
# The phone page runs on this address and may call the REST part (it still needs HUB_TOKEN).
WEB_ORIGIN = os.environ.get("HUB_WEB_ORIGIN", "https://captaincrunchrocks.github.io")
store = Store(os.environ.get("HUB_DB", "hub.db"))

RO = ToolAnnotations(readOnlyHint=True, openWorldHint=False)
WR = ToolAnnotations(readOnlyHint=False, destructiveHint=False, openWorldHint=False)
DEL = ToolAnnotations(readOnlyHint=False, destructiveHint=True, openWorldHint=False)

mcp = MCPServer(
    name="Handheld Assistant",
    instructions=(
        "Personal to-do list, calendar and meeting notes shared with the user's e-ink "
        "desk display and voice remote. Times are local to the hub's time zone "
        f"({TZ}), written as ISO 8601 without an offset. Use pin_to_screen to show the "
        "user something on the display (a reminder, a summary, a heads-up); keep pins "
        "short, they appear on a 648x480 black-and-white screen. Ask before deleting. "
        "The user's own notes are kept apart and can't be read here."
    ),
)


def local_now() -> datetime:
    return datetime.now(ZoneInfo(TZ)).replace(tzinfo=None)


# ======================= MCP tools (Claude connector) =======================

@mcp.tool(annotations=RO)
def list_tasks(status: str = "open", due_before: str = "") -> list[dict]:
    """List tasks. status: "open", "done" or "all". due_before: optional ISO date/datetime."""
    return store.tasks(status, due_before)


@mcp.tool(annotations=WR)
def add_task(title: str, due: str = "", notes: str = "", priority: int = 1) -> dict:
    """Add a task. due: ISO local date or datetime, or empty. priority: 0 low, 1 normal, 2 high."""
    return store.create("tasks", {"title": title, "due": due, "notes": notes,
                                  "priority": max(0, min(2, priority)), "source": "claude"})


@mcp.tool(annotations=WR)
def update_task(task_id: str, title: str | None = None, due: str | None = None,
                notes: str | None = None, priority: int | None = None,
                done: bool | None = None) -> dict:
    """Change a task. Only the fields you pass are changed."""
    t = store.update("tasks", task_id, {"title": title, "due": due, "notes": notes,
                                         "priority": priority, "done": done})
    return t or {"error": f"no task {task_id}"}


@mcp.tool(annotations=WR)
def complete_task(task_id: str) -> dict:
    """Mark a task done."""
    return store.update("tasks", task_id, {"done": True}) or {"error": f"no task {task_id}"}


@mcp.tool(annotations=DEL)
def delete_task(task_id: str) -> dict:
    """Delete a task (removed from the phone and the display too)."""
    return {"deleted": store.delete("tasks", task_id)}


@mcp.tool(annotations=RO)
def list_events(start_date: str = "", end_date: str = "") -> list[dict]:
    """List calendar events starting in [start_date, end_date). ISO dates. Defaults: today to +7 days."""
    today = local_now().date()
    start = start_date or today.isoformat()
    end = end_date or (today + timedelta(days=7)).isoformat()
    return store.events(start, end)


@mcp.tool(annotations=WR)
def add_event(title: str, start: str, end: str = "", location: str = "", notes: str = "") -> dict:
    """Add a calendar event. start/end: ISO local datetime (or a date for all-day)."""
    return store.create("events", {"title": title, "start": start, "end": end,
                                   "location": location, "notes": notes, "source": "claude"})


@mcp.tool(annotations=WR)
def update_event(event_id: str, title: str | None = None, start: str | None = None,
                 end: str | None = None, location: str | None = None,
                 notes: str | None = None) -> dict:
    """Change an event. Only the fields you pass are changed."""
    e = store.update("events", event_id, {"title": title, "start": start, "end": end,
                                           "location": location, "notes": notes})
    return e or {"error": f"no event {event_id}"}


@mcp.tool(annotations=DEL)
def delete_event(event_id: str) -> dict:
    """Delete an event."""
    return {"deleted": store.delete("events", event_id)}


@mcp.tool(annotations=RO)
def list_meetings(limit: int = 10) -> list[dict]:
    """Recent recorded meetings: title, time, summary, decisions (no transcript)."""
    return store.meetings(limit)


@mcp.tool(annotations=RO)
def get_meeting(meeting_id: str) -> dict:
    """One meeting with its full transcript, its suggested action items (task_id is set
    once an item is accepted as a task) and any tasks added during it."""
    m = store.get("meetings", meeting_id)
    if not m or m["deleted"]:
        return {"error": f"no meeting {meeting_id}"}
    m["action_tasks"] = [store.get("tasks", i) for i in m["action_task_ids"]]
    return m


@mcp.tool(annotations=WR)
def accept_action_item(meeting_id: str, index: int, accept: bool = True) -> dict:
    """Turn a meeting's suggested action item (0-based index in action_items) into a task,
    or with accept=false take it back off the task list. Only do this when the user asks."""
    m = store.set_action_item(meeting_id, index, accept)
    return m or {"error": f"no action item {index} in meeting {meeting_id}"}


@mcp.tool(annotations=RO)
def search(query: str) -> dict:
    """Search tasks, events and meeting notes/transcripts for a word or phrase."""
    return store.search(query)


@mcp.tool(annotations=WR)
def pin_to_screen(text: str, hours: float = 24) -> dict:
    """Show a short note on the e-ink display's Today screen for `hours` (0 = until removed)."""
    return store.pin(text[:280], hours, source="claude")


@mcp.tool(annotations=DEL)
def unpin(pin_id: str) -> dict:
    """Remove a note from the display."""
    return {"deleted": store.delete("pins", pin_id)}


@mcp.tool(annotations=RO)
def get_screen() -> dict:
    """What the display's Today screen shows right now."""
    return screen_doc()


def screen_doc() -> dict:
    now = local_now()
    today = now.date()
    events = [e for e in store.events(now.isoformat(timespec="minutes")[:16], (today + timedelta(days=2)).isoformat())]
    tasks = store.tasks("open")
    pins = store.pins()
    return {
        "rev": store.rev(),
        "date": now.strftime("%a %d %b"),
        "time": now.strftime("%H:%M"),
        "events": [{"id": e["id"], "title": e["title"], "start": e["start"]} for e in events[:4]],
        "tasks": [{"id": t["id"], "title": t["title"], "due": t["due"], "priority": t["priority"]}
                  for t in tasks[:6]],
        "tasks_open": len(tasks),
        "pin": {"id": pins[0]["id"], "text": pins[0]["text"]} if pins else None,
    }


# ======================= REST for the iPhone app =======================

def authed(request: Request) -> bool:
    got = request.headers.get("authorization", "")
    return bool(TOKEN) and hmac.compare_digest(got, f"Bearer {TOKEN}")


def deny() -> JSONResponse:
    return JSONResponse({"error": "unauthorized"}, status_code=401)


@mcp.custom_route("/health", methods=["GET"])
async def health(request: Request):
    # connector: a public HTTPS host is configured, so claude.ai can reach /mcp
    return JSONResponse({"ok": True, "rev": store.rev(), "stt": stt.available(), "claude": ex.ready(),
                         "connector": bool(PUBLIC_HOST)})


@mcp.custom_route("/api/sync", methods=["GET"])
async def sync(request: Request):
    if not authed(request):
        return deny()
    since = int(request.query_params.get("since", "0"))
    return JSONResponse({**store.changed_since(since), "codes": True})       # codes: recordings of kind "code" are understood


@mcp.custom_route("/api/screen", methods=["GET"])
async def screen(request: Request):
    if not authed(request):
        return deny()
    return JSONResponse(screen_doc())


@mcp.custom_route("/api/{table}", methods=["POST"])
async def create(request: Request):
    if not authed(request):
        return deny()
    table = request.path_params["table"]
    if table not in ("tasks", "events", "notes", "pins"):
        return JSONResponse({"error": "unknown table"}, status_code=404)
    body = await request.json()
    body.setdefault("source", "app")
    return JSONResponse(store.create(table, body), status_code=201)


@mcp.custom_route("/api/{table}/{id}", methods=["PATCH", "DELETE"])
async def change(request: Request):
    if not authed(request):
        return deny()
    table, id_ = request.path_params["table"], request.path_params["id"]
    if table == "clips":                 # this route is matched first for DELETE
        return await clip(request)
    if table not in ("tasks", "events", "notes", "pins"):
        return JSONResponse({"error": "unknown table"}, status_code=404)
    if request.method == "DELETE":
        return JSONResponse({"deleted": store.delete(table, id_)})
    row = store.update(table, id_, await request.json())
    return JSONResponse(row) if row else JSONResponse({"error": "not found"}, status_code=404)


@mcp.custom_route("/api/meetings/{id}/items/{index}", methods=["POST"])
async def action_item(request: Request):
    """Body: {"accept": true|false}. Accept a meeting's action item as a task, or undo it."""
    if not authed(request):
        return deny()
    body = await request.json()
    try:
        index = int(request.path_params["index"])
    except ValueError:
        return JSONResponse({"error": "bad index"}, status_code=400)
    m = store.set_action_item(request.path_params["id"], index, bool(body.get("accept", True)))
    return JSONResponse(m) if m else JSONResponse({"error": "not found"}, status_code=404)


@mcp.custom_route("/api/clips/{id}", methods=["GET", "POST", "DELETE"])
async def clip(request: Request):
    """A recording from the phone (clips.py). GET: its state, or which parts are here.
    POST {"parts": n, "kind", "started_at", "ended_at"}: all parts are sent, turn it into tasks."""
    if not authed(request):
        return deny()
    id_ = request.path_params["id"]
    try:
        if request.method == "DELETE":
            clips.delete(id_)
            return JSONResponse({"deleted": True})
        return JSONResponse(clips.finish(id_, await request.json()) if request.method == "POST" else clips.get(id_))
    except ValueError as e:
        return JSONResponse({"error": str(e)}, status_code=400)


@mcp.custom_route("/api/clips/{id}/{n}", methods=["PUT"])
async def clip_part(request: Request):
    """Part n (from 0) of a recording: whole 166-byte audio packets, 2 MB at most."""
    if not authed(request):
        return deny()
    if int(request.headers.get("content-length") or 0) > Clips.MAX_PART:
        return JSONResponse({"error": "too large"}, status_code=413)
    try:
        clips.put(request.path_params["id"], int(request.path_params["n"]), await request.body())
    except ValueError as e:
        return JSONResponse({"error": str(e)}, status_code=400)
    return JSONResponse({"ok": True})


@mcp.custom_route("/api/transcript", methods=["POST"])
async def transcript(request: Request):
    """Body: {"text": "...", "kind": "ptt"|"meeting", "started_at": "", "ended_at": ""}."""
    if not authed(request):
        return deny()
    body = await request.json()
    return JSONResponse(await run_in_threadpool(_ingest, body.get("text", ""), body.get("kind", "ptt"),
                                                body.get("started_at", ""), body.get("ended_at", "")))


@mcp.custom_route("/api/audio", methods=["POST"])
async def audio(request: Request):
    """Raw WAV body (16 kHz mono), answered when it is done: for short clips from the iPhone app.
    Query: ?kind=ptt|meeting&started_at=&ended_at= (ISO 8601). The phone page uses /api/clips."""
    if not authed(request):
        return deny()
    if not stt.available():
        return JSONResponse({"error": "no speech-to-text on the hub; send text to /api/transcript"},
                            status_code=501)
    with tempfile.NamedTemporaryFile(suffix=".wav") as f:
        f.write(await request.body())
        f.flush()
        text = await run_in_threadpool(stt.transcribe, f.name)
    q = request.query_params
    return JSONResponse(await run_in_threadpool(_ingest, text, q.get("kind", "ptt"), q.get("started_at", ""),
                                                q.get("ended_at", "")))


# Speech that starts with "note" (or نوت, ملاحظة, ملحوظة), also after a few words such as "please add a" or
# "عايز أكتب", is written down as it is and never goes to Claude.
_SEP = r"[\s.,:;،؛!\-–—\"“”\u064b-\u0652]"
NOTE = re.compile(
    _SEP + r"*(?:(?:please|can|could|you|i|want|wanna|need|would|like|to|let|me|add|take|make|save|record|write|create|down|"
    r"this|is|it's|my|a|an|the|new|another|quick|voice|ok|okay|"
    r"عايز|عاوز|عايزة|عاوزة|ممكن|لو|سمحت|اعمل|أعمل|اعملي|اكتب|أكتب|اكتبلي|سجل|سجّل|سجلي|سجللي|خد|خدلي|ضيف|أضيف|اضيف|أضف|اضف|دي|لي)"
    + _SEP + r"+){0,8}(?:notes?(?:\s+to\s+self)?|نوتس?|نوت[ةه]|(?:ال)?ملاحظ(?:[ةه]|ات)|(?:ال)?ملحوظ(?:[ةه]|ات))(?!\w)"
    r"(?:\s+جديد[ةه](?!\w))?" + _SEP + "*", re.I)


def _ingest(text: str, kind: str, started_at: str = "", ended_at: str = "", id_: str = "") -> dict:
    """id_: the recording's id. A note gets the same one, so the phone can find its audio."""
    if kind == "code":                       # said to a locked display: only the phone knows the code
        return {"transcript": text, "reply": "", "tasks_added": [], "tasks_done": [], "events_added": [], "meeting": None}
    start = NOTE.match(text) if kind in ("ptt", "note") else None
    if start or kind == "note":              # kind "note": recorded with the Notes page's own button
        body = text[start.end() if start else 0:].strip()
        if body:
            store.create("notes", {"id": id_, "text": body, "at": started_at or now_utc(), "source": "voice"})
        return {"transcript": text, "reply": "Note saved" if body else "Didn't catch the note", "note": bool(body),
                "tasks_added": [], "tasks_done": [], "events_added": [], "meeting": None}
    if not text.strip():
        return {"transcript": text, "reply": "Didn't catch anything", "tasks_added": [], "tasks_done": [],
                "events_added": [], "meeting": None}
    if not ex.ready():
        raise RuntimeError("The Claude key is missing on the hub")
    # "Tomorrow" counts from when it was said, not from when the phone found a signal.
    try:
        said = datetime.fromisoformat(started_at).astimezone(ZoneInfo(TZ))
    except ValueError:
        said = datetime.now(ZoneInfo(TZ))
    try:
        result = ex.extract(text, kind, TZ, store.tasks("open"),
                            store.events(said.date().isoformat(), (said.date() + timedelta(days=14)).isoformat()), now=said)
    except ex.anthropic.APIStatusError as e:
        raise RuntimeError(f"Claude answered {e.status_code}" + {
            400: ": check credit and data retention in the Claude Console", 401: ": the key was refused",
            403: ": the key was refused", 429: ": too many requests"}.get(e.status_code, "")) from e
    return {"transcript": text,
            **ex.apply(store, result, kind, text, source="voice" if kind == "ptt" else "meeting",
                       started_at=started_at, ended_at=ended_at)}


clips = Clips(store, os.path.join(os.path.dirname(os.path.abspath(os.environ.get("HUB_DB", "hub.db"))), "clips"), _ingest)


class McpKey:
    """Lets a request through to /mcp only with "Authorization: Bearer <HUB_MCP_SECRET>"."""
    def __init__(self, app):
        self.app = app

    async def __call__(self, scope, receive, send):
        if scope["type"] == "http" and scope["path"].rstrip("/") == "/mcp":
            got = dict(scope["headers"]).get(b"authorization", b"")
            if not hmac.compare_digest(got, b"Bearer " + MCP_SECRET.encode()):
                return await JSONResponse({"error": "unauthorized"}, status_code=401,
                                          headers={"WWW-Authenticate": "Bearer"})(scope, receive, send)
        await self.app(scope, receive, send)


def build_app():
    if not MCP_SECRET or len(MCP_SECRET) < 24:
        raise SystemExit("Set HUB_MCP_SECRET to a long random string (24+ characters)")
    hosts = ["127.0.0.1:*", "localhost:*"] + ([PUBLIC_HOST] if PUBLIC_HOST else [])
    app = mcp.streamable_http_app(
        streamable_http_path="/mcp",
        stateless_http=True,
        json_response=True,
        transport_security=TransportSecuritySettings(allowed_hosts=hosts,
                                                     allowed_origins=["https://claude.ai"]),
    )
    app.add_middleware(McpKey)
    app.add_middleware(CORSMiddleware, allow_origins=[WEB_ORIGIN],
                       allow_methods=["GET", "POST", "PUT", "PATCH", "DELETE"],
                       allow_headers=["authorization", "content-type"])
    return app


if __name__ == "__main__":
    import uvicorn
    if not TOKEN:
        raise SystemExit("Set HUB_TOKEN (the iPhone app sends it as a bearer token)")
    clips.start()
    uvicorn.run(build_app(), host=os.environ.get("HUB_BIND", "127.0.0.1"), port=int(os.environ.get("HUB_PORT", "8787")))
