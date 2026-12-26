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
    print("all hub tests passed")


asyncio.run(main())
