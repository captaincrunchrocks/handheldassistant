"""SQLite store: the single source of truth for tasks, events, meetings, notes and screen pins.

Every write bumps a global revision number (rev). Clients (the iPhone app, the
display via the app) ask for "everything changed since rev N" and get deletions as
tombstones (deleted = 1), so sync is one simple call.
"""
from __future__ import annotations

import json
import sqlite3
import threading
import uuid
from datetime import datetime, timedelta, timezone
from typing import Any

SCHEMA = """
CREATE TABLE IF NOT EXISTS meta (k TEXT PRIMARY KEY, v TEXT);
CREATE TABLE IF NOT EXISTS tasks (
  id TEXT PRIMARY KEY, title TEXT NOT NULL, notes TEXT DEFAULT '', due TEXT DEFAULT '',
  priority INTEGER DEFAULT 1, done INTEGER DEFAULT 0, done_at TEXT DEFAULT '', hidden INTEGER DEFAULT 0,
  source TEXT DEFAULT '', created_at TEXT, updated_at TEXT, rev INTEGER, deleted INTEGER DEFAULT 0);
CREATE TABLE IF NOT EXISTS events (
  id TEXT PRIMARY KEY, title TEXT NOT NULL, start TEXT NOT NULL, "end" TEXT DEFAULT '',
  location TEXT DEFAULT '', notes TEXT DEFAULT '', source TEXT DEFAULT '',
  created_at TEXT, updated_at TEXT, rev INTEGER, deleted INTEGER DEFAULT 0);
CREATE TABLE IF NOT EXISTS meetings (
  id TEXT PRIMARY KEY, title TEXT DEFAULT '', started_at TEXT DEFAULT '', ended_at TEXT DEFAULT '',
  transcript TEXT DEFAULT '', summary TEXT DEFAULT '', decisions TEXT DEFAULT '[]',
  action_task_ids TEXT DEFAULT '[]', action_items TEXT DEFAULT '[]', created_at TEXT, updated_at TEXT, rev INTEGER, deleted INTEGER DEFAULT 0);
CREATE TABLE IF NOT EXISTS notes (
  id TEXT PRIMARY KEY, text TEXT NOT NULL, short TEXT DEFAULT '', at TEXT DEFAULT '', source TEXT DEFAULT '', hidden INTEGER DEFAULT 0,
  created_at TEXT, updated_at TEXT, rev INTEGER, deleted INTEGER DEFAULT 0);
CREATE TABLE IF NOT EXISTS pins (
  id TEXT PRIMARY KEY, text TEXT NOT NULL, source TEXT DEFAULT '', expires_at TEXT DEFAULT '',
  created_at TEXT, updated_at TEXT, rev INTEGER, deleted INTEGER DEFAULT 0);
CREATE TABLE IF NOT EXISTS clips (
  id TEXT PRIMARY KEY, kind TEXT DEFAULT 'ptt', started_at TEXT DEFAULT '', ended_at TEXT DEFAULT '',
  state TEXT DEFAULT 'waiting', transcript TEXT DEFAULT '', pos INTEGER DEFAULT 0, heard INTEGER DEFAULT 0,
  reply TEXT DEFAULT '', error TEXT DEFAULT '', tries INTEGER DEFAULT 0, next_try REAL DEFAULT 0,
  made TEXT DEFAULT '');
CREATE INDEX IF NOT EXISTS tasks_rev ON tasks(rev);
CREATE INDEX IF NOT EXISTS events_rev ON events(rev);
CREATE INDEX IF NOT EXISTS events_start ON events(start);
CREATE INDEX IF NOT EXISTS meetings_rev ON meetings(rev);
CREATE INDEX IF NOT EXISTS notes_rev ON notes(rev);
CREATE INDEX IF NOT EXISTS pins_rev ON pins(rev);
"""

TABLES = {
    "tasks": ["title", "notes", "due", "priority", "done", "done_at", "source", "hidden"],     # hidden: kept off the display
    "events": ["title", "start", "end", "location", "notes", "source"],
    "meetings": ["title", "started_at", "ended_at", "transcript", "summary", "decisions", "action_task_ids",
                 "action_items"],
    "notes": ["text", "short", "at", "source", "hidden"],     # the user's own: no connector tool. short: two lines, when text is longer
    "pins": ["text", "source", "expires_at"],
}


JSON_FIELDS = ("decisions", "action_task_ids", "action_items")


def now_utc() -> str:
    return datetime.now(timezone.utc).isoformat(timespec="seconds")


def new_id() -> str:
    return uuid.uuid4().hex[:10]


class Store:
    def __init__(self, path: str = "hub.db"):
        self.db = sqlite3.connect(path, check_same_thread=False)
        self.db.row_factory = sqlite3.Row
        self.lock = threading.Lock()
        with self.lock:
            self.db.executescript(SCHEMA)
            # databases from before these columns existed
            for table, col, kind in (("meetings", "action_items", "TEXT DEFAULT '[]'"), ("notes", "short", "TEXT DEFAULT ''"),
                                     ("clips", "made", "TEXT DEFAULT ''"), ("tasks", "hidden", "INTEGER DEFAULT 0"),
                                     ("notes", "hidden", "INTEGER DEFAULT 0")):
                if col not in {r[1] for r in self.db.execute(f"PRAGMA table_info({table})")}:
                    self.db.execute(f"ALTER TABLE {table} ADD COLUMN {col} {kind}")
            self.db.execute("INSERT OR IGNORE INTO meta VALUES ('rev', '0')")
            self.db.commit()

    # ---- recordings being worked on (clips.py) ----
    def read(self, sql: str, *args: Any) -> dict[str, Any] | None:
        with self.lock:
            r = self.db.execute(sql, args).fetchone()
        return dict(r) if r else None

    def write(self, sql: str, *args: Any) -> None:
        with self.lock:
            self.db.execute(sql, args)
            self.db.commit()

    # ---- revision counter ----
    def _bump(self) -> int:
        cur = self.db.execute("UPDATE meta SET v = CAST(v AS INTEGER) + 1 WHERE k = 'rev' RETURNING v")
        return int(cur.fetchone()[0])

    def rev(self) -> int:
        return int(self.db.execute("SELECT v FROM meta WHERE k = 'rev'").fetchone()[0])

    # ---- generic CRUD ----
    def _row(self, table: str, row: sqlite3.Row | None) -> dict[str, Any] | None:
        if row is None:
            return None
        d = dict(row)
        for k in ("done", "deleted", "hidden"):
            if k in d:
                d[k] = bool(d[k])
        for k in JSON_FIELDS:
            if k in d and isinstance(d[k], str):
                d[k] = json.loads(d[k] or "[]")
        return d

    def get(self, table: str, id_: str) -> dict[str, Any] | None:
        row = self.db.execute(f"SELECT * FROM {table} WHERE id = ?", (id_,)).fetchone()
        return self._row(table, row)

    def create(self, table: str, fields: dict[str, Any]) -> dict[str, Any]:
        cols = TABLES[table]
        data = {k: fields[k] for k in cols if k in fields and fields[k] is not None}
        for k in JSON_FIELDS:
            if k in data and not isinstance(data[k], str):
                data[k] = json.dumps(data[k], ensure_ascii=False)
        if "hidden" in data:
            data["hidden"] = 1 if data["hidden"] else 0
        id_ = str(fields.get("id") or new_id())
        ts = now_utc()
        with self.lock:
            # The phone repeats a request whose answer it never got: same id, nothing new.
            old = self.db.execute(f"SELECT * FROM {table} WHERE id = ?", (id_,)).fetchone()
            if old:
                return self._row(table, old)
            rev = self._bump()
            names = ", ".join(f'"{c}"' for c in data)
            marks = ", ".join("?" for _ in data)
            sep = ", " if data else ""
            self.db.execute(
                f"INSERT INTO {table} (id{sep}{names}, created_at, updated_at, rev) "
                f"VALUES (?{sep}{marks}, ?, ?, ?)",
                (id_, *data.values(), ts, ts, rev),
            )
            self.db.commit()
        return self.get(table, id_)

    def update(self, table: str, id_: str, fields: dict[str, Any]) -> dict[str, Any] | None:
        cols = TABLES[table]
        data = {k: v for k, v in fields.items() if k in cols and v is not None}
        if table == "tasks" and "done" in data:
            data["done"] = 1 if data["done"] else 0
            data["done_at"] = now_utc() if data["done"] else ""
        for k in JSON_FIELDS:
            if k in data and not isinstance(data[k], str):
                data[k] = json.dumps(data[k], ensure_ascii=False)
        if "hidden" in data:
            data["hidden"] = 1 if data["hidden"] else 0
        if table == "notes" and "text" in data:
            data.setdefault("short", "")         # the old two lines no longer fit
        if self.get(table, id_) is None:
            return None
        with self.lock:
            rev = self._bump()
            sets = ", ".join(f'"{k}" = ?' for k in data)
            sep = ", " if data else ""
            self.db.execute(
                f"UPDATE {table} SET {sets}{sep}updated_at = ?, rev = ? WHERE id = ?",
                (*data.values(), now_utc(), rev, id_),
            )
            self.db.commit()
        return self.get(table, id_)

    def delete(self, table: str, id_: str) -> bool:
        if self.get(table, id_) is None:
            return False
        with self.lock:
            rev = self._bump()
            self.db.execute(f"UPDATE {table} SET deleted = 1, updated_at = ?, rev = ? WHERE id = ?",
                            (now_utc(), rev, id_))
            self.db.commit()
        return True

    def put_back(self, table: str, id_: str, fields: dict[str, Any]) -> dict[str, Any]:
        """Create, or bring back what was deleted under this id, with these fields."""
        if self.get(table, id_) is None:
            return self.create(table, {**fields, "id": id_})
        self.write(f"UPDATE {table} SET deleted = 0 WHERE id = ?", id_)
        return self.update(table, id_, fields)

    def changed_since(self, rev: int) -> dict[str, Any]:
        out: dict[str, Any] = {"rev": self.rev()}
        for t in TABLES:
            rows = self.db.execute(f"SELECT * FROM {t} WHERE rev > ? ORDER BY rev", (rev,)).fetchall()
            if t == "meetings":   # transcripts can be large; the app fetches one on demand
                out[t] = [{k: v for k, v in self._row(t, r).items() if k != "transcript"} for r in rows]
            else:
                out[t] = [self._row(t, r) for r in rows]
        return out

    # ---- queries ----
    def notes_without_short(self) -> list[dict[str, Any]]:
        with self.lock:
            rows = self.db.execute("SELECT * FROM notes WHERE deleted = 0 AND short = ''").fetchall()
        return [self._row("notes", r) for r in rows]

    def tasks(self, status: str = "open", due_before: str = "") -> list[dict[str, Any]]:
        q = "SELECT * FROM tasks WHERE deleted = 0"
        args: list[Any] = []
        if status == "open":
            q += " AND done = 0"
        elif status == "done":
            q += " AND done = 1"
        if due_before:
            q += " AND due != '' AND due <= ?"
            args.append(due_before)
        q += " ORDER BY done, CASE WHEN due = '' THEN 1 ELSE 0 END, due, priority DESC, created_at"
        return [self._row("tasks", r) for r in self.db.execute(q, args).fetchall()]

    def events(self, start: str = "", end: str = "") -> list[dict[str, Any]]:
        q = "SELECT * FROM events WHERE deleted = 0"
        args: list[Any] = []
        if start:
            q += " AND start >= ?"
            args.append(start)
        if end:
            q += " AND start < ?"
            args.append(end)
        q += " ORDER BY start"
        return [self._row("events", r) for r in self.db.execute(q, args).fetchall()]

    def meetings(self, limit: int = 10) -> list[dict[str, Any]]:
        rows = self.db.execute(
            "SELECT * FROM meetings WHERE deleted = 0 ORDER BY started_at DESC, created_at DESC LIMIT ?",
            (limit,)).fetchall()
        return [{k: v for k, v in self._row("meetings", r).items() if k != "transcript"} for r in rows]

    def pins(self, at: str | None = None) -> list[dict[str, Any]]:
        at = at or now_utc()
        rows = self.db.execute(
            "SELECT * FROM pins WHERE deleted = 0 AND (expires_at = '' OR expires_at > ?) "
            "ORDER BY created_at DESC", (at,)).fetchall()
        return [self._row("pins", r) for r in rows]

    def search(self, text: str, limit: int = 20) -> dict[str, list[dict[str, Any]]]:
        like = f"%{text}%"
        res: dict[str, list[dict[str, Any]]] = {}
        res["tasks"] = [self._row("tasks", r) for r in self.db.execute(
            "SELECT * FROM tasks WHERE deleted = 0 AND (title LIKE ? OR notes LIKE ?) LIMIT ?",
            (like, like, limit))]
        res["events"] = [self._row("events", r) for r in self.db.execute(
            "SELECT * FROM events WHERE deleted = 0 AND (title LIKE ? OR notes LIKE ? OR location LIKE ?) "
            "ORDER BY start LIMIT ?", (like, like, like, limit))]
        res["meetings"] = [
            {k: v for k, v in self._row("meetings", r).items() if k != "transcript"}
            for r in self.db.execute(
                "SELECT * FROM meetings WHERE deleted = 0 AND (title LIKE ? OR summary LIKE ? OR transcript LIKE ?) "
                "ORDER BY started_at DESC LIMIT ?", (like, like, like, limit))]
        return res

    def pin(self, text: str, hours: float = 24, source: str = "") -> dict[str, Any]:
        exp = (datetime.now(timezone.utc) + timedelta(hours=hours)).isoformat(timespec="seconds") if hours > 0 else ""
        return self.create("pins", {"text": text, "source": source, "expires_at": exp})

    # ---- meeting action items ----
    def set_action_item(self, meeting_id: str, index: int, accept: bool) -> dict[str, Any] | None:
        """Accept a meeting's suggested action item as a task, or take it back off the list."""
        m = self.get("meetings", meeting_id)
        if m is None or m["deleted"] or not 0 <= index < len(m["action_items"]):
            return None
        items = m["action_items"]
        item = dict(items[index])
        task_id = item.get("task_id", "")
        if accept and not task_id:
            notes = f"From meeting: {m['title']}" if m["title"] else "From a meeting"
            if item.get("owner"):
                notes += f" ({item['owner']})"
            task = self.create("tasks", {"title": item["title"], "due": item.get("due", ""),
                                         "notes": notes, "source": "meeting"})
            item["task_id"] = task["id"]
        elif not accept and task_id:
            self.delete("tasks", task_id)
            item["task_id"] = ""
        items[index] = item
        return self.update("meetings", meeting_id, {"action_items": items})

