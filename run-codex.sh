#!/usr/bin/env bash
set -euo pipefail

# Pull unified API key directly from macOS Keychain (never stored plaintext in config.toml)
FREELLMAPI_API_KEY="$(security find-generic-password -a "$USER" -s "freellmapi-unified-api-key" -w)"
export FREELLMAPI_API_KEY
export NO_PROXY="${NO_PROXY:+${NO_PROXY},}127.0.0.1,localhost"
export no_proxy="${no_proxy:+${no_proxy},}127.0.0.1,localhost"

if command -v codex >/dev/null 2>&1; then
  exec codex "$@"
else
  exec npx -y @openai/codex "$@"
fi
