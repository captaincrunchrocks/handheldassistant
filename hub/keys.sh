#!/usr/bin/env bash
# Adds or changes the two paid keys that turn speech into tasks. Run it on the Pi after install.sh:
#   bash hub/keys.sh
# For the phone's "Sync with Claude" button:   bash hub/keys.sh sync
# What you paste is not shown, is stored only on this Pi, and only root can read it.
set -euo pipefail
ENV=/etc/handheld-hub.env
sudo test -f "$ENV" || { echo "Run install.sh first." >&2; exit 1; }
ask() {   # name, question
  local k
  printf '\n%s\nPaste the key and press Enter (nothing appears). Enter alone changes nothing: ' "$2"
  IFS= read -rs k || true
  k=${k//[[:space:]]/}
  [ -n "$k" ] || { echo "unchanged"; return; }
  [[ $k =~ ^[A-Za-z0-9_.-]{20,}$ ]] || { echo "That doesn't look like a key. Nothing changed." >&2; return; }
  { sudo grep -v "^$1=" "$ENV" || true; printf '%s=%s\n' "$1" "$k"; } | sudo sh -c "umask 077; cat > $ENV.new && mv $ENV.new $ENV"
  echo "saved"
}
if [ "${1:-}" = sync ]; then
  cat <<'HELP'

At claude.ai/code/routines open the task that copies your Claude tasks here > Edit > + next to Trigger > API.
HELP
  printf '\n1. Paste the Fire URL and press Enter: '
  IFS= read -r u; u=${u//[[:space:]]/}
  [[ $u =~ ^https://api\.anthropic\.com/v1/claude_code/routines/[A-Za-z0-9_-]+/fire$ ]] \
    || { echo "That isn't a Fire URL (it starts with https://api.anthropic.com and ends with /fire). Nothing changed." >&2; exit 1; }
  { sudo grep -v "^CLAUDE_SYNC_URL=" "$ENV" || true; printf 'CLAUDE_SYNC_URL=%s\n' "$u"; } | sudo sh -c "umask 077; cat > $ENV.new && mv $ENV.new $ENV"
  ask CLAUDE_SYNC_TOKEN "2. Tap Generate token there and copy it. It can only start that one task."
  sudo systemctl restart handheld-hub
  echo "Done. The button on the phone's Today page works in a few seconds."
  exit 0
fi
ask STT_KEY "1. Speech to text: OpenAI key (platform.openai.com/api-keys). Recordings are sent to OpenAI."
ask ANTHROPIC_API_KEY "2. Text to tasks: Claude Console key (platform.claude.com). The text is sent to Anthropic."
sudo systemctl restart handheld-hub
PORT=$(sudo sed -n 's/^HUB_PORT=//p' "$ENV")
for _ in $(seq 60); do H=$(curl -fs "http://127.0.0.1:${PORT:-8787}/health") && break; sleep 1; done
on() { [[ ${H:-} == *"\"$1\":true"* ]] && echo "key is set" || echo "NO KEY"; }
printf '\nSpeech to text: %s\nText to tasks:  %s\n' "$(on stt)" "$(on claude)"
