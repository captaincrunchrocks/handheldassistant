#!/usr/bin/env bash
# Installs or updates the hub on a Raspberry Pi, and gives it a public HTTPS address with
# Tailscale Funnel. Run it as your normal user:   bash hub/install.sh
# Running it again updates the code and keeps your data and keys.
# Options (environment): HUB_TZ=Africa/Cairo   HUB_PORT=8787
set -euo pipefail
APP=/opt/handheld-hub ENV=/etc/handheld-hub.env UNIT=/etc/systemd/system/handheld-hub.service
SRC=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
say() { printf '\n== %s\n' "$*"; }
die() { printf '\nSTOPPED: %s\n' "$*" >&2; exit 1; }
[ "$(id -u)" -ne 0 ] || die "run this as your normal user, without sudo. It asks for sudo itself."
old() { sudo sed -n "s/^$1=//p" "$ENV" 2>/dev/null || true; }
sudo -v

PORT=${HUB_PORT:-$(old HUB_PORT)}; PORT=${PORT:-8787}
ZONE=${HUB_TZ:-$(old HUB_TZ)}; ZONE=${ZONE:-$(timedatectl show -p Timezone --value)}
[ -f "/usr/share/zoneinfo/$ZONE" ] || die "unknown time zone '$ZONE'. Example: HUB_TZ=Africa/Cairo bash hub/install.sh"
if ! systemctl is-active -q handheld-hub && ss -ltnH "sport = :$PORT" | grep -q .; then
  die "port $PORT is already used by another program. Choose another: HUB_PORT=8790 bash hub/install.sh"
fi

say "1/4 Installing the hub in $APP"
sudo apt-get update -qq
sudo apt-get install -y -qq python3-venv python3-dev gcc libffi-dev curl >/dev/null
sudo mkdir -p "$APP"
sudo install -m 644 "$SRC"/{app,clips,extract,store,stt}.py "$SRC/requirements.txt" "$APP/"
[ -x "$APP/venv/bin/python" ] || sudo python3 -m venv "$APP/venv"
sudo "$APP/venv/bin/pip" install -q --disable-pip-version-check --prefer-binary -r "$APP/requirements.txt"

say "2/4 Connecting to Tailscale"
command -v tailscale >/dev/null || curl -fsSL https://tailscale.com/install.sh | sh
state() { tailscale status --json 2>/dev/null | python3 -c '
import json, sys
try: d = json.load(sys.stdin)
except ValueError: d = {}
print(d.get("BackendState", ""), (d.get("Self") or {}).get("DNSName", "").rstrip("."))'; }
if [ "$(state | cut -d" " -f1)" != Running ]; then
  echo "Open the link below in any browser and sign in (a free account is enough)."
  sudo tailscale up
fi
HOST=$(state | cut -d" " -f2)
[ -n "$HOST" ] || die "Tailscale gave no address. Turn on MagicDNS at https://login.tailscale.com/admin/dns and run this again."
# Never replace something else that is already shared from this Pi.
OTHER=$(sudo tailscale serve status --json 2>/dev/null | PORT=$PORT python3 -c '
import json, os, sys
try: d = json.load(sys.stdin) or {}
except ValueError: d = {}
mine = "http://127.0.0.1:" + os.environ["PORT"]
bad = [k for k, v in (d.get("Web") or {}).items() if k.endswith(":443")
       and [h.get("Proxy") for h in (v.get("Handlers") or {}).values()] != [mine]]
bad += [p for p, v in (d.get("TCP") or {}).items() if p == "443" and not v.get("HTTPS")]
print(" ".join(bad))')
[ -z "$OTHER" ] || die "Tailscale already shares something else on this Pi ($OTHER). Nothing was changed there."

say "3/4 Starting the hub"
key() { python3 -c 'import secrets, sys
a = "abcdefghjkmnpqrstuvwxyz23456789"
print("-".join("".join(secrets.choice(a) for _ in range(5)) for _ in range(int(sys.argv[1]))))' "$1"; }
TOKEN=$(old HUB_TOKEN); TOKEN=${TOKEN:-$(key 4)}
MCP=$(old HUB_MCP_SECRET); MCP=${MCP:-$(key 6)}
KEEP=$(sudo grep -Ev '^(HUB_TOKEN|HUB_MCP_SECRET|HUB_TZ|HUB_PORT|HUB_PUBLIC_HOST|HUB_DB)=' "$ENV" 2>/dev/null || true)
sudo install -m 600 /dev/null "$ENV.new"
printf '%s\n' "HUB_TOKEN=$TOKEN" "HUB_MCP_SECRET=$MCP" "HUB_TZ=$ZONE" "HUB_PORT=$PORT" \
  "HUB_PUBLIC_HOST=$HOST" "HUB_DB=/var/lib/handheld-hub/hub.db" ${KEEP:+"$KEEP"} | sudo tee "$ENV.new" >/dev/null
sudo mv "$ENV.new" "$ENV"
sudo tee "$UNIT" >/dev/null <<UNITFILE
[Unit]
Description=Handheld Assistant hub
After=network-online.target
Wants=network-online.target

[Service]
EnvironmentFile=$ENV
# The Claude library looks for a home folder, and a throw-away user has none.
Environment=HOME=/var/lib/handheld-hub
WorkingDirectory=$APP
ExecStart=$APP/venv/bin/python app.py
Restart=always
RestartSec=5
# Its own throw-away user: it can write only its database and can't read home folders.
DynamicUser=yes
StateDirectory=handheld-hub
StateDirectoryMode=0700
UMask=0077
ProtectSystem=strict
ProtectHome=yes
PrivateTmp=yes
PrivateDevices=yes
NoNewPrivileges=yes
CapabilityBoundingSet=
RestrictAddressFamilies=AF_INET AF_INET6 AF_UNIX
MemoryMax=400M

[Install]
WantedBy=multi-user.target
UNITFILE
sudo systemctl daemon-reload
sudo systemctl enable -q handheld-hub
sudo systemctl restart handheld-hub
ok=
for _ in $(seq 60); do curl -fs "http://127.0.0.1:$PORT/health" >/dev/null && { ok=1; break; }; sleep 1; done
[ -n "$ok" ] || { sudo journalctl -u handheld-hub -n 25 --no-pager; die "the hub didn't start. The lines above say why."; }

say "4/4 Giving it a public address"
echo "If a link appears, open it and approve Funnel. This then continues by itself."
sudo tailscale funnel --bg "$PORT"

cat <<DONE

============================================================
The hub is running. Time zone: $ZONE

PHONE PAGE  (Bluefy > Device > Hub)
  Address:  https://$HOST
  Token:    $TOKEN

CLAUDE  (claude.ai/customize/connectors > Add custom connector)
  URL:             https://$HOST/mcp
  Sign-in method:  API key, sent as "Authorization: Bearer"
  Key:             $MCP

SPEECH TO TASKS:   $(grep -q '^STT_KEY=' <<<"$KEEP" && echo on || echo "off. To turn it on: bash $SRC/keys.sh")

Keep both keys private: anyone who has one can read and change your lists.
A new address can take up to 10 minutes to work.
Test it on your phone with Wi-Fi off:  https://$HOST/health
See this again: run this script again.   Log: sudo journalctl -u handheld-hub -n 50
============================================================
DONE
