#!/usr/bin/env bash
set -euo pipefail

export PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"

ROOT_DIR="/Users/chloe/Documents/Project/router"
LOG_DIR="${ROOT_DIR}/.logs"

for name in freellmapi 9router; do
  PID_FILE="${LOG_DIR}/${name}.pid"
  if [ -f "${PID_FILE}" ]; then
    PID=$(cat "${PID_FILE}")
    if kill -0 "${PID}" 2>/dev/null; then
      kill "${PID}" && echo "[STOP] Stopped ${name} (PID ${PID})"
    fi
    rm -f "${PID_FILE}"
  fi
done

for port in 3001 20128; do
  PIDS=$(/usr/sbin/lsof -tiTCP:${port} -sTCP:LISTEN 2>/dev/null || true)
  if [ -n "${PIDS}" ]; then
    kill ${PIDS} && echo "[STOP] Stopped listener on port ${port}"
  fi
done

# Switch Codex back to real OpenAI mode (removes managed provider block, preserves [projects.*])
CODEX_CFG="${HOME}/.codex/config.toml"
if [ -f "${CODEX_CFG}" ]; then
  /opt/homebrew/bin/node -e '
    const fs = require("fs");
    const p = process.env.HOME + "/.codex/config.toml";
    let text = fs.readFileSync(p, "utf8");
    text = text.replace(/# freellmapi:start[\s\S]*?# freellmapi:end\n*/g, "");
    text = text.replace(/# codex-mode:start[\s\S]*?# codex-mode:end\n*/g, "");
    text = text.replace(/^model_provider\s*=\s*"(freellmapi|fosta|flyrouter)"\s*\n?/gm, "");
    fs.writeFileSync(p, text.trimStart(), { mode: 0o600 });
  '
  echo "[CODEX] Switched ~/.codex/config.toml back to Codex Real (OpenAI auth)"
fi
# Restore OpenAI auth.json if stashed so Codex Real works without re-login
if [ ! -f "${HOME}/.codex/auth.json" ] && [ -f "${HOME}/.codex/auth.json.openai.bak" ]; then
  mv "${HOME}/.codex/auth.json.openai.bak" "${HOME}/.codex/auth.json"
  chmod 600 "${HOME}/.codex/auth.json"
fi
/bin/launchctl unsetenv FREELLMAPI_API_KEY 2>/dev/null || true
