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
