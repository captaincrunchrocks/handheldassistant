"""Offline smoke test: python test_hub.py (needs requirements.txt + httpx). Makes no Claude call."""
import os, sys, asyncio, tempfile
os.environ.update(HUB_TOKEN="t0k", HUB_MCP_SECRET="s" * 30,
                  HUB_DB=os.path.join(tempfile.mkdtemp(), "t.db"), HUB_TZ="Africa/Cairo")
sys.path.insert(0, ".")
import httpx, app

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

            r = await c.post("/api/tasks", headers=H, json={"title": "Call the landlord", "due": "2026-12-23"})
            check(r.status_code in (200, 201) and r.json()["title"] == "Call the landlord", "create task")
            tid = r.json()["id"]
            await c.patch(f"/api/tasks/{tid}", headers=H, json={"done": True})
            tasks = (await c.get("/api/sync?since=0", headers=H)).json()["tasks"]
            check(any(t["id"] == tid and t["done"] for t in tasks), "PATCH done=true")

            url = f"/mcp/{'s' * 30}"
            r = await c.post(url, headers=MH, json={"jsonrpc": "2.0", "id": 1, "method": "initialize", "params": {
                "protocolVersion": "2025-06-18", "capabilities": {}, "clientInfo": {"name": "t", "version": "1"}}})
            check(r.status_code == 200 and "result" in r.json(), "MCP initialize")
            r = await c.post(url, headers=MH, json={"jsonrpc": "2.0", "id": 2, "method": "tools/list", "params": {}})
            names = [t["name"] for t in r.json()["result"]["tools"]]
            check(len(names) == 15 and "pin_to_screen" in names, f"MCP tools/list ({len(names)} tools)")
            r = await c.post(url, headers=MH, json={"jsonrpc": "2.0", "id": 3, "method": "tools/call", "params": {
                "name": "pin_to_screen", "arguments": {"text": "Dentist 4pm - leave by 3:30"}}})
            check(r.status_code == 200 and not r.json()["result"].get("isError"), "MCP pin_to_screen")
            scr = (await c.get("/api/screen", headers=H)).json()
            check((scr.get("pin") or {}).get("text", "").startswith("Dentist"), "pin shows on /api/screen")
            r = await c.post("/mcp/wrong", headers=MH, json={})
            check(r.status_code == 404, "wrong MCP path is 404")
    print("all hub tests passed")


asyncio.run(main())
