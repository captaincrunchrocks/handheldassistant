"""Offline smoke test: python test_hub.py (needs requirements.txt). Makes no Claude call."""
import os, sys, asyncio, tempfile
os.environ.update(HUB_TOKEN="t0k", HUB_MCP_SECRET="s" * 30,
                  HUB_DB=os.path.join(tempfile.mkdtemp(), "t.db"), HUB_TZ="Africa/Cairo")
sys.path.insert(0, ".")
try:
    import httpx
except ImportError:
    import httpx2 as httpx
import app

a = app.build_app()
H = {"authorization": "Bearer t0k"}
MH = {"accept": "application/json, text/event-stream", "content-type": "application/json"}


def check(cond, what):
    print(("ok   " if cond else "FAIL ") + what)
    if not cond:
        sys.exit(1)


async def main():
    tr = httpx.ASGITransport(app=a)
    async with a.router.lifespan_context(a):
        async with httpx.AsyncClient(transport=tr, base_url="http://localhost:8787") as c:
            check((await c.get("/health")).status_code == 200, "health")
            check((await c.get("/api/sync")).status_code == 401, "REST refuses a missing token")

            pre = {"access-control-request-method": "PATCH", "access-control-request-headers": "authorization,content-type"}
            r = await c.options("/api/tasks/x", headers={"origin": app.WEB_ORIGIN, **pre})
            check(r.headers.get("access-control-allow-origin") == app.WEB_ORIGIN, "phone page may call REST")
            r = await c.options("/api/tasks/x", headers={"origin": "https://example.com", **pre})
            check("access-control-allow-origin" not in r.headers, "other pages may not")

            r = await c.post("/api/tasks", headers=H, json={"title": "Call the landlord", "due": "2026-12-23"})
            check(r.status_code in (200, 201) and r.json()["title"] == "Call the landlord", "create task")
            tid = r.json()["id"]
            await c.patch(f"/api/tasks/{tid}", headers=H, json={"done": True})
            tasks = (await c.get("/api/sync?since=0", headers=H)).json()["tasks"]
            check(any(t["id"] == tid and t["done"] for t in tasks), "PATCH done=true")

            # kept off the display: still a task or a note, and Claude's edits leave it so
            h = (await c.post("/api/tasks", headers=H, json={"title": "Paint the fence", "hidden": True})).json()
            check(h["hidden"] is True and "Paint the fence" not in str((await c.get("/api/screen", headers=H)).json()), "a hidden task is not on the screen")
            check(any(t["id"] == h["id"] for t in app.list_tasks()) and app.update_task(h["id"], notes="blue")["hidden"] is True, "Claude still sees it and doesn't bring it back")
            h = (await c.patch(f"/api/tasks/{h['id']}", headers=H, json={"hidden": False})).json()
            check(h["hidden"] is False and "Paint the fence" in str((await c.get("/api/screen", headers=H)).json()), "and it can be put back")
            await c.delete(f"/api/tasks/{h['id']}", headers=H)
            n = (await c.post("/api/notes", headers=H, json={"text": "Fence: two coats"})).json()
            check(n["hidden"] is False and (await c.patch(f"/api/notes/{n['id']}", headers=H, json={"hidden": True})).json()["hidden"] is True, "a note can be hidden too")
            await c.delete(f"/api/notes/{n['id']}", headers=H)
            check((await c.get("/api/sync", headers=H)).json()["hides"] is True, "the pages can tell that this hub does it")

            url, KEY = "/mcp", "Bearer " + "s" * 30
            ini = {"jsonrpc": "2.0", "id": 0, "method": "initialize", "params": {
                "protocolVersion": "2025-06-18", "capabilities": {}, "clientInfo": {"name": "t", "version": "1"}}}
            for what, h in {"no key": {}, "a wrong key": {"authorization": "Bearer x"}, "the app's token": H}.items():
                for u in (url, url + "/"):
                    check((await c.post(u, headers={**MH, **h}, json=ini)).status_code in (401, 404), f"{u} refuses {what}")
            check((await c.get("/api/sync", headers={"authorization": KEY})).status_code == 401, "REST refuses Claude's key")
            MH["authorization"] = KEY
            r = await c.post(url, headers=MH, json={"jsonrpc": "2.0", "id": 1, "method": "initialize", "params": {
                "protocolVersion": "2025-06-18", "capabilities": {}, "clientInfo": {"name": "t", "version": "1"}}})
            check(r.status_code == 200 and "result" in r.json(), "MCP initialize")
            r = await c.post(url, headers=MH, json={"jsonrpc": "2.0", "id": 2, "method": "tools/list", "params": {}})
            names = [t["name"] for t in r.json()["result"]["tools"]]
            check(len(names) == 16 and "accept_action_item" in names, f"MCP tools/list ({len(names)} tools)")
            r = await c.post(url, headers=MH, json={"jsonrpc": "2.0", "id": 3, "method": "tools/call", "params": {
                "name": "pin_to_screen", "arguments": {"text": "Dentist 4pm - leave by 3:30"}}})
            check(r.status_code == 200 and not r.json()["result"].get("isError"), "MCP pin_to_screen")
            scr = (await c.get("/api/screen", headers=H)).json()
            check((scr.get("pin") or {}).get("text", "").startswith("Dentist"), "pin shows on /api/screen")
            # meeting action items: suggested, then accepted as a task, then taken back
            import extract
            m = extract.apply(app.store, {"add_tasks": [], "complete_task_ids": [], "add_events": [],
                                          "meeting": {"title": "Design review", "summary": "s", "decisions": ["d"],
                                                      "action_items": [{"title": "Send STLs", "due": "", "owner": "Hany"}]},
                                          "reply": "ok"}, "meeting", "transcript", "meeting")["meeting"]
            check(m["action_items"][0]["task_id"] == "", "meeting action item starts as a suggestion")
            r = await c.post(f"/api/meetings/{m['id']}/items/0", headers=H, json={"accept": True})
            tid2 = r.json()["action_items"][0]["task_id"]
            tasks = (await c.get("/api/sync?since=0", headers=H)).json()["tasks"]
            check(any(t["id"] == tid2 and t["title"] == "Send STLs" and not t["deleted"] for t in tasks), "accept makes a task")
            r = await c.post(f"/api/meetings/{m['id']}/items/0", headers=H, json={"accept": False})
            check(r.json()["action_items"][0]["task_id"] == "", "undo clears it")
            check((await c.get("/health")).json()["connector"] is False, "health reports no public host")
            r = await c.post("/mcp/wrong", headers=MH, json={})
            check(r.status_code == 404, "wrong MCP path is 404")
            r1 = (await c.post("/api/tasks", headers=H, json={"id": "p1", "title": "Once"})).json()
            r2 = (await c.post("/api/tasks", headers=H, json={"id": "p1", "title": "Once"})).json()
            check(r1 == r2 and r1["id"] == "p1", "a repeated create from the phone makes one task")
            await recordings(c)
    print("all hub tests passed")


async def recordings(c):
    """Parts in any order, twice, with a hub restart and failing services in between."""
    import io, json, subprocess, wave, threading, http.server
    import clips, stt
    here = os.path.dirname(os.path.abspath(__file__))
    tmp = tempfile.mkdtemp()
    subprocess.run([sys.executable, "-B", os.path.join(here, "../app/Checks/make_packets.py")], cwd=tmp, check=True)
    packets, pcm = (open(f"{tmp}/{n}.bin", "rb").read() for n in ("packets", "pcm"))
    parts = [packets[i:i + 166 * 40] for i in range(0, len(packets), 166 * 40)]
    got = []

    class Service(http.server.BaseHTTPRequestHandler):      # stands in for the speech-to-text service
        code = 500

        def do_POST(self):
            got.append((self.path, self.headers["authorization"], self.rfile.read(int(self.headers["content-length"]))))
            out = json.dumps({"text": "buy milk tomorrow"}).encode()
            self.send_response(Service.code)
            self.send_header("content-length", str(len(out)))
            self.end_headers()
            self.wfile.write(out)

        def log_message(self, *a): pass

    srv = http.server.HTTPServer(("127.0.0.1", 0), Service)
    threading.Thread(target=srv.serve_forever, daemon=True).start()

    u, info = "/api/clips/l1abc", {"parts": len(parts), "kind": "ptt", "started_at": "2026-12-20T21:30:00.000Z"}
    check((await c.get(u)).status_code == 401, "recordings need the token")
    check((await c.put(u + "/0", content=parts[0])).status_code == 401, "parts need the token")
    check((await c.get(u, headers=H)).json() == {"id": "l1abc", "state": "new", "parts": []}, "unknown recording is new")
    check((await c.get("/api/clips/..%2Fx", headers=H)).status_code in (400, 404, 405), "a path is not an id")
    check((await c.put(u + "/0", headers=H, content=b"x" * 100)).status_code == 400, "refuses a broken part")
    await c.put(f"{u}/1", headers=H, content=parts[1])
    check((await c.post(u, headers=H, json=info)).status_code == 400, "refuses to start with parts missing")
    check((await c.get(u, headers=H)).json()["parts"] == [1], "says which parts it has")
    for n in (2, 0, 1):
        await c.put(f"{u}/{n}", headers=H, content=parts[n]) if n < len(parts) else None
    for _ in range(2):
        check((await c.post(u, headers=H, json=info)).json()["state"] == "waiting", "recording accepted")

    app.clips.step()
    r = (await c.get(u, headers=H)).json()
    check(r["state"] == "waiting" and "not set up" in r["error"], "without a key the recording waits and says why")
    os.environ.update(STT_KEY="secret-key", STT_URL=f"http://127.0.0.1:{srv.server_port}/v1")
    check(app.clips.step() is False, "it doesn't retry at once")
    app.clips = clips.Clips(app.store, app.clips.folder, app._ingest)       # restart
    app.clips.step()
    r = (await c.get(u, headers=H)).json()
    check("500" in r["error"] and "secret" not in r["error"], "a failing service is reported without the key")
    Service.code = 200
    await c.post(u, headers=H, json=info)
    app.ex.ready = lambda: False
    app.clips.step()
    r = (await c.get(u, headers=H)).json()
    check(r["transcript"] == "buy milk tomorrow" and "Claude key" in r["error"], "text is kept when the Claude key is missing")
    body = got[-1][2]
    sent = body[body.index(b"RIFF"):]
    with wave.open(io.BytesIO(sent)) as w:
        check(w.readframes(w.getnframes())[:len(pcm)] == pcm, "audio sent equals the reference decoder, gaps silent")
    check(got[-1][0] == "/v1/audio/transcriptions" and body.count(b'name="languages[]"') == 2, "both languages are hinted")

    said = {}
    app.ex.ready = lambda: True
    app.ex.extract = lambda text, kind, tz, tasks, events, now: said.update(now=now) or {
        "add_tasks": [{"title": "Buy milk", "due": "2026-12-21"}], "complete_task_ids": [], "add_events": [], "reply": "Added"}
    n = len(got)
    await c.post(u, headers=H, json=info)
    app.clips.step()
    r = (await c.get(u, headers=H)).json()
    check(r["state"] == "done" and r["reply"] == "Added", "recording becomes a task")
    check(len(got) == n, "the audio is not sent (or paid for) twice")
    check(said["now"].isoformat()[:16] == "2026-12-20T23:30", "dates count from when it was said, in local time")
    check(not os.path.exists(os.path.join(app.clips.folder, "l1abc")), "audio is deleted from the hub")
    await c.post(u, headers=H, json=info)
    app.clips.step()
    check(sum(t["title"] == "Buy milk" for t in app.store.tasks()) == 1, "announcing it again adds nothing")
    await c.put("/api/clips/l2/0", headers=H, content=parts[0])
    await c.request("DELETE", "/api/clips/l2", headers=H)
    check(not os.path.exists(os.path.join(app.clips.folder, "l2")) and app.clips.step() is False, "a deleted recording is dropped")

    def no_claude(*a, **k): raise AssertionError("a note went to Claude")
    app.ex.extract, app.ex.ready = no_claude, lambda: False              # not even a key is needed
    said_note = lambda t, i: app._ingest(t, "ptt", "2026-12-20T21:30:00.000Z", "", i)
    for i, (t, want) in enumerate({"Note: the blue box has the spare keys": "the blue box has the spare keys",
                                   "ملاحظة، المفاتيح في الدرج": "المفاتيح في الدرج", "نوت الباسورد مع كريم": "الباسورد مع كريم",
                                   "Take a note. $5 per box": "$5 per box", "note to self, call back": "call back",
                                   "Please add a note: the gate code changed": "the gate code changed",
                                   "I want to make a new note, call the lab": "call the lab",
                                   "عايز أكتب ملاحظة جديدة: التكييف بينقط": "التكييف بينقط"}.items()):
        r = said_note(t, f"n{i}")
        check(r["note"] and app.store.get("notes", f"n{i}")["text"] == want, f"note kept as said: {want}")
    said_note("Note: said twice", "n0")
    check(app.store.get("notes", "n0")["text"] == "the blue box has the spare keys", "a repeated note is not saved again")
    check(not said_note("Note.", "n9")["note"] and app.store.get("notes", "n9") is None, "an empty note is not saved")
    check(app._ingest("The gate code changed", "note", "", "", "b1")["note"] and app.store.get("notes", "b1")["text"] == "The gate code changed",
          "a recording from the Notes page needs no \"note\" first")
    check(not any(app.NOTE.match(t) for t in ("Notebook for Sara", "Notify Karim", "Buy a note pad", "نوتيلا للبيت", "Call Karim", "I want to call Sara about the note", "Add a task to note the prices",
                                               "ممكن تكلم كريم على الملاحظات")),
          "other words are not notes")
    app.ex.ready = lambda: True
    await c.put("/api/clips/l3/0", headers=H, content=parts[0])
    await c.post("/api/clips/l3", headers=H, json={"parts": 1, "kind": "ptt", "started_at": "2026-12-20T21:30:00.000Z"})
    app.stt.transcribe_piece = lambda wav: "Note, spare keys"
    app.clips.step()
    r = (await c.get("/api/clips/l3", headers=H)).json()
    check((r["state"], r["kind"], r["reply"]) == ("done", "note", "Note saved"), "a spoken note says it is a note")
    extract, app.ex.extract = app.ex.extract, None                        # a lock code never reaches Claude
    count = len(app.store.tasks("open"))
    await c.put("/api/clips/l4/0", headers=H, content=parts[0])
    await c.post("/api/clips/l4", headers=H, json={"parts": 1, "kind": "code", "started_at": "2026-12-20T21:30:00.000Z"})
    app.stt.transcribe_piece = lambda wav: "4 8 1 5"
    app.clips.step()
    r = (await c.get("/api/clips/l4", headers=H)).json()
    check((r["state"], r["kind"], r["transcript"]) == ("done", "code", "4 8 1 5") and len(app.store.tasks("open")) == count, "a lock code is only turned into text")
    app.ex.extract = extract
    check((await c.get("/api/sync?since=0", headers=H)).json()["codes"] is True, "the phone can tell that the hub knows lock codes")
    sync = (await c.get("/api/sync?since=0", headers=H)).json()["notes"]
    check(any(n["id"] == "l3" and n["text"] == "spare keys" and n["at"].startswith("2026-12-20") for n in sync), "the phone gets it")
    await c.post("/api/notes", headers=H, json={"id": "t1", "text": "zebra"})
    await c.patch("/api/notes/t1", headers=H, json={"text": "zebra two"})
    check(app.store.get("notes", "t1")["text"] == "zebra two", "typed notes can be added and changed")
    check("zebra" not in json.dumps(app.search("zebra")) and "zebra" not in json.dumps(app.get_screen()), "Claude's tools don't show notes")

    # a recording put somewhere else
    ex, live = app.ex, lambda t: [x for x in app.store.changed_since(0)[t] if not x["deleted"]]
    text = "Garden shed: " + "the lights need their own switch " * 6
    seen = []
    def pick(t, kind, tz, tasks, events, now, only=""):
        seen.append((t, only))
        return {"add_tasks": [{"title": "Fix the lights"}] if only in ("", "tasks") else [],
                "add_events": [{"title": "Shed visit", "start": ""}] if only == "events" else [], "reply": "ok"}
    app.ex.extract, app.ex.ready = pick, lambda: True
    app.stt.transcribe_piece = lambda wav: text
    await c.put("/api/clips/m1/0", headers=H, content=parts[0])
    await c.post("/api/clips/m1", headers=H, json={"parts": 1, "kind": "ptt", "started_at": "2026-12-20T21:30:00.000Z"})
    app.clips.step()
    to = lambda i, t: c.post(f"/api/clips/{i}/to", headers=H, json={"to": t})
    check((await c.get("/api/clips/m1", headers=H)).json()["to"] == ["tasks"], "a recording says where it went")
    check((await c.post("/api/clips/m1/to", json={"to": "notes"})).status_code == 401, "moving needs the token")
    check((await to("m1", "pins")).status_code == 400 and (await to("nope", "notes")).status_code == 404, "bad places and unknown recordings are refused")
    r = (await to("m1", "notes")).json()
    check(r["to"] == ["notes"] and r["kind"] == "note" and app.store.get("notes", "m1")["text"] == text.strip(), "task to note, with the full text")
    check(not any(t["title"] == "Fix the lights" for t in live("tasks")), "the task is taken back")
    def down(*a, **k): raise RuntimeError("Claude answered 500")
    app.ex.extract = down
    check((await to("m1", "events")).status_code == 503 and not app.store.get("notes", "m1")["deleted"], "when Claude fails nothing is lost")
    app.ex.extract = pick
    app.store.update("notes", "m1", {"text": "Corrected by hand"})
    r = (await to("m1", "events")).json()
    e = [x for x in live("events") if x["title"] == "Shed visit"]
    check(r["to"] == ["events"] and seen[-1] == ("Corrected by hand", "events") and e[0]["start"] == "2026-12-20", "note to calendar, on the day it was said")
    check(app.store.get("notes", "m1")["deleted"], "the note is taken back")
    n = len(seen)
    await to("m1", "events")
    check(len(seen) == n and len([x for x in live("events") if x["title"] == "Shed visit"]) == 1, "asking twice changes nothing")
    await to("m1", "notes")
    check(not app.store.get("notes", "m1")["deleted"] and not any(x["title"] == "Shed visit" for x in live("events")), "and back to notes")
    app.store.write("INSERT INTO clips (id, kind, state, transcript, made) VALUES ('m2', 'meeting', 'done', 'long talk', ?)",
                    json.dumps([["meetings", app.store.create("meetings", {"title": "Review", "summary": "Two walls move", "decisions": ["Start in May"]})["id"]]]))
    r = (await to("m2", "notes")).json()
    check(r["kind"] == "meeting" and app.store.get("notes", "m2n")["text"] == "Review\nTwo walls move\nStart in May", "a meeting's notes can go to notes too")
    app.store.write("INSERT INTO clips (id, kind, state, transcript) VALUES ('m3', 'ptt', 'done', 'from before')")
    check("still there" in (await to("m3", "tasks")).json()["reply"], "for a recording from before the update it says what it can't take back")

    # Sync with Claude
    ask, fires = lambda: c.post("/api/claude/sync", headers=H), []
    class Answer:
        def __enter__(self): return self
        def __exit__(self, *a): pass
        def read(self): return b"{}"
    def fire(req, timeout):
        fires.append(req)
        if fail: raise app.urllib.error.HTTPError(req.full_url, fail, "", {}, None)
        return Answer()
    real, app.urllib.request.urlopen, fail = app.urllib.request.urlopen, fire, 0
    check((await c.post("/api/claude/sync")).status_code == 401, "asking Claude needs the token")
    check((await ask()).status_code == 501, "and says when it is not set up")
    os.environ.update(CLAUDE_SYNC_URL="https://example.com/v1/claude_code/routines/trig_1/fire", CLAUDE_SYNC_TOKEN="fire-secret")
    check((await ask()).status_code == 501 and not fires, "the token goes to no other address")
    os.environ["CLAUDE_SYNC_URL"] = "https://api.anthropic.com/v1/claude_code/routines/trig_1/fire"
    fail = 401
    r = await ask()
    check(r.status_code == 502 and "refused" in r.json()["error"] and "fire-secret" not in r.text, "a refusal is explained")
    fail = 0
    check((await ask()).json()["already"] is False and (await ask()).json()["already"] is True and len(fires) == 2, "two taps start it once")
    check(fires[-1].get_header("Authorization") == "Bearer fire-secret" and (await c.get("/api/sync?since=0", headers=H)).json()["claude_sync"]["on"], "the task's own token is sent")
    app.urllib.request.urlopen = real

    # two lines
    app._later.clear()
    asked = []
    app.ex.shorten = lambda t: asked.append(t) or "Garden shed: lights"
    app.store.update("notes", "m1", {"text": text})
    while app._shorten_one(): pass
    x = app.store.get("notes", "m1")
    check(x["short"] == "Garden shed: lights" and x["text"] == text and len(asked) == 2 and "Two walls move" in asked[1] + asked[0], "a long note gets two lines and keeps its text; short ones never go to Claude")
    app.store.update("notes", "m1", {"text": text + "more"})
    check(app.store.get("notes", "m1")["short"] == "", "a changed note loses its old two lines")
    def no(t): asked.append(t); raise RuntimeError("no credit")
    app.ex.shorten = no
    app._shorten_one()
    check(app._shorten_one() is False and len(asked) == 3, "a failure is not repeated at once")
    r = ex.apply(app.store, {"add_tasks": [{"title": "word " * 40}]}, "ptt", "", "voice")["tasks_added"][0]
    check(len(r["title"]) <= 75 and r["notes"].startswith("word word"), "a long title is cut and kept in the details")

    long = f"{tmp}/long.wav"                                              # 25 min of noise, quiet at 9:45
    noise = os.urandom(32000 * 5)
    with wave.open(long, "wb") as w:
        w.setparams((1, 2, 16000, 0, "NONE", ""))
        for i in range(300):
            w.writeframes(bytes(len(noise)) if i == 117 else noise)
    ps = list(stt.pieces(long))
    check(len(ps) == 3 and ps[-1][1] == 25 * 60 * 16000 and max(len(p) for p, _ in ps) < 25e6, "long meetings go in pieces under 25 MB")
    check(585 <= ps[0][1] / 16000 <= 590, f"cut in the quiet part ({ps[0][1] / 16000:.1f} s)")


asyncio.run(main())
