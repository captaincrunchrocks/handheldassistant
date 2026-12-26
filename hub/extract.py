"""Turn a transcript (push-to-talk clip or whole meeting) into tasks, events and notes.

One Claude call with a fixed JSON schema (structured outputs), so the result can be
applied to the store without guessing. English, Egyptian Arabic and mixed speech go
in as-is; titles come back in the language the speaker used.
"""
from __future__ import annotations

import json
import os
from datetime import datetime
from zoneinfo import ZoneInfo

import anthropic

MODEL = os.environ.get("HUB_MODEL", "claude-opus-5-6")

_s = {"type": "string"}
SCHEMA = {
    "type": "object",
    "additionalProperties": False,
    "required": ["add_tasks", "complete_task_ids", "add_events", "meeting", "reply"],
    "properties": {
        "add_tasks": {"type": "array", "items": {
            "type": "object", "additionalProperties": False,
            "required": ["title", "due", "priority", "notes"],
            "properties": {
                "title": _s,
                "due": {**_s, "description": "ISO 8601 local date or datetime, or empty string"},
                "priority": {"type": "integer", "enum": [0, 1, 2]},
                "notes": _s}}},
        "complete_task_ids": {"type": "array", "items": _s,
                              "description": "ids of existing open tasks the speaker says are done"},
        "add_events": {"type": "array", "items": {
            "type": "object", "additionalProperties": False,
            "required": ["title", "start", "end", "location"],
            "properties": {
                "title": _s,
                "start": {**_s, "description": "ISO 8601 local datetime (or date for all-day)"},
                "end": {**_s, "description": "ISO 8601 local datetime, or empty string"},
                "location": _s}}},
        "meeting": {
            "type": "object", "additionalProperties": False,
            "required": ["title", "summary", "decisions", "action_items"],
            "properties": {
                "title": _s,
                "summary": {**_s, "description": "empty for a push-to-talk clip"},
                "decisions": {"type": "array", "items": _s},
                "action_items": {"type": "array", "items": {
                    "type": "object", "additionalProperties": False,
                    "required": ["title", "due", "owner"],
                    "properties": {
                        "title": _s,
                        "due": {**_s, "description": "ISO 8601 local date or datetime, or empty string"},
                        "owner": {**_s, "description": "who agreed to do it, as named in the meeting, or empty"}}}}}},
        "reply": {**_s, "description": "one short line for the e-ink screen confirming what was done"},
    },
}

SYSTEM = """You turn speech transcripts into a personal to-do list and calendar.
The speaker mixes English and Egyptian Arabic. Keep each title in the language and
script the speaker used, short (under 60 characters), and drop filler words.

Rules:
- Resolve relative dates ("tomorrow", "next Thursday", "بكرة", "الخميس الجاي") against
  the current local time given below, and write them as ISO 8601 local times with no offset.
- Something with a fixed time and place, or a meeting with people, is an event.
  Something to do is a task. When a task has a deadline, put it in due.
- Only mark an existing task done when the speaker clearly says it is finished; use its id.
- For a meeting transcript, fill meeting.title, meeting.summary (5-10 lines),
  meeting.decisions and meeting.action_items (every action item agreed, with who took it).
  Action items are suggestions the owner accepts later, so do NOT also put them in
  add_tasks; use add_tasks in a meeting only when the speaker says "add this to my list".
  For a push-to-talk clip leave meeting fields empty.
- If nothing actionable was said, return empty lists and say so in reply.
- reply is shown on a small e-ink screen: one line, under 70 characters."""


def ready() -> bool:
    return bool(os.environ.get("ANTHROPIC_API_KEY") or os.environ.get("ANTHROPIC_AUTH_TOKEN")
                or os.path.isdir(os.path.expanduser("~/.config/anthropic")))      # ant auth login


def extract(transcript: str, kind: str, tz: str, open_tasks: list[dict], upcoming: list[dict],
            client: anthropic.Anthropic | None = None, now: datetime | None = None) -> dict:
    """kind is "ptt" (push-to-talk clip) or "meeting". now: when it was said, which can be hours
    before it reaches the hub. Returns the schema above as a dict."""
    client = client or anthropic.Anthropic()
    now = now or datetime.now(ZoneInfo(tz))
    context = {
        "now_local": now.isoformat(timespec="minutes"),
        "weekday": now.strftime("%A"),
        "timezone": tz,
        "kind": kind,
        "open_tasks": [{"id": t["id"], "title": t["title"], "due": t["due"]} for t in open_tasks[:100]],
        "upcoming_events": [{"title": e["title"], "start": e["start"]} for e in upcoming[:50]],
    }
    with client.beta.messages.stream(
        model=MODEL,
        max_tokens=16000,
        system=SYSTEM,
        thinking={"type": "adaptive"},
        output_config={"effort": "medium",
                       "format": {"type": "json_schema", "schema": SCHEMA}},
        betas=["server-side-fallback-2026-07-01"],
        fallbacks="default",
        messages=[{"role": "user", "content": [
            {"type": "text", "text": "Context:\n" + json.dumps(context, ensure_ascii=False)},
            {"type": "text", "text": f"Transcript ({kind}):\n{transcript}"},
        ]}],
    ) as stream:
        msg = stream.get_final_message()

    if msg.stop_reason != "end_turn":   # refusal, max_tokens, schema_enforcement_failed
        raise RuntimeError(f"extraction stopped: {msg.stop_reason}")
    text = next(b.text for b in reversed(msg.content) if b.type == "text")
    return json.loads(text)


def apply(store, result: dict, kind: str, transcript: str, source: str,
          started_at: str = "", ended_at: str = "") -> dict:
    """Write an extraction result to the store. Returns what changed."""
    added = [store.create("tasks", {**t, "source": source}) for t in result.get("add_tasks", [])
             if t.get("title")]
    done = [store.update("tasks", i, {"done": True}) for i in result.get("complete_task_ids", [])]
    events = [store.create("events", {**e, "source": source}) for e in result.get("add_events", [])
              if e.get("title") and e.get("start")]
    meeting = None
    if kind == "meeting":
        m = result.get("meeting") or {}
        meeting = store.create("meetings", {
            "title": m.get("title", ""), "summary": m.get("summary", ""),
            "decisions": m.get("decisions", []), "transcript": transcript,
            "action_items": [{"title": a["title"], "due": a.get("due", ""),
                              "owner": a.get("owner", ""), "task_id": ""}
                             for a in m.get("action_items", []) if a.get("title")],
            "started_at": started_at, "ended_at": ended_at,
            "action_task_ids": [t["id"] for t in added]})
    return {"reply": result.get("reply", ""), "tasks_added": added,
            "tasks_done": [d for d in done if d], "events_added": events, "meeting": meeting}
