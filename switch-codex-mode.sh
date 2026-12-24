#!/usr/bin/env bash
set -euo pipefail

export PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"

MODE="${1:-}"
CODEX_CFG="${HOME}/.codex/config.toml"
mkdir -p "${HOME}/.codex"

# Always inject available Keychain keys into macOS GUI session (FOSTA_API_KEY only when mode=fosta)
for pair in \
  "FREELLMAPI_API_KEY:freellmapi-unified-api-key" \
  "FLYROUTER_API_KEY:flyrouter-api-key"; do
  VAR="${pair%%:*}"
  SVC="${pair#*:}"
  if VAL="$(/usr/bin/security find-generic-password -a "$USER" -s "$SVC" -w 2>/dev/null)" && [ -n "$VAL" ]; then
    /bin/launchctl setenv "$VAR" "$VAL" || true
  fi
done
if [ "${MODE}" = "fosta" ]; then
  if VAL="$(/usr/bin/security find-generic-password -a "$USER" -s "fosta-api-key" -w 2>/dev/null)" && [ -n "$VAL" ]; then
    /bin/launchctl setenv FOSTA_API_KEY "$VAL" || true
  fi
else
  /bin/launchctl unsetenv FOSTA_API_KEY 2>/dev/null || true
fi
/bin/launchctl setenv NO_PROXY "127.0.0.1,localhost" || true

# Strip existing managed provider block while preserving [projects.*] and user tables
EXISTING=""
if [ -f "${CODEX_CFG}" ]; then
  EXISTING="$(/opt/homebrew/bin/node -e '
    const fs = require("fs");
    let t = fs.readFileSync(process.argv[1], "utf8");
    t = t.replace(/# freellmapi:start[\s\S]*?# freellmapi:end\n*/g, "");
    t = t.replace(/# codex-mode:start[\s\S]*?# codex-mode:end\n*/g, "");
    t = t.replace(/^model_provider\s*=\s*"(freellmapi|fosta|flyrouter)"\s*\n?/gm, "");
    process.stdout.write(t.trim());
  ' "${CODEX_CFG}")"
fi

write_with_header() {
  local header="$1"
  {
    printf "%s\n" "${header}"
    if [ -n "${EXISTING}" ]; then
      printf "\n%s\n" "${EXISTING}"
    fi
  } > "${CODEX_CFG}"
  chmod 600 "${CODEX_CFG}"
}

case "${MODE}" in
  fosta)
    write_with_header '# codex-mode:start
# active_mode=fosta
model = "gpt-6.2-sol"
model_provider = "fosta"
approval_policy = "on-request"
sandbox_mode = "workspace-write"
model_context_window = 500000
model_auto_compact_token_limit = 120000
tool_output_token_limit = 20000

[model_providers.fosta]
name = "Fosta"
base_url = "https://codex.fosta.app/v1"
wire_api = "responses"
env_key = "FOSTA_API_KEY"
requires_openai_auth = false
# codex-mode:end'
    echo "[CODEX] Switched to Fosta Native (gpt-6.2-sol / 6.3-astra / 6-luna)"
    ;;
  flyrouter)
    write_with_header '# codex-mode:start
# active_mode=flyrouter
model = "deepseek-v4.1-flash-1214-free"
model_provider = "flyrouter"
approval_policy = "on-request"
sandbox_mode = "workspace-write"
model_context_window = 1000000
model_auto_compact_token_limit = 120000
tool_output_token_limit = 20000

[model_providers.flyrouter]
name = "FlyRouter"
base_url = "https://api.flyrouter.ai/v1"
wire_api = "responses"
env_key = "FLYROUTER_API_KEY"
requires_openai_auth = false
# codex-mode:end'
    echo "[CODEX] Switched to FlyRouter Free (deepseek-v4.1-flash-1214-free, 1M ctx)"
    ;;
  freellmapi)
    write_with_header '# codex-mode:start
# active_mode=freellmapi
model = "auto"
model_provider = "freellmapi"
approval_policy = "on-request"
sandbox_mode = "workspace-write"
model_context_window = 128000
model_auto_compact_token_limit = 40000
tool_output_token_limit = 20000

[model_providers.freellmapi]
name = "FreeLLMAPI"
base_url = "http://127.0.0.1:3001/v1"
wire_api = "responses"
env_key = "FREELLMAPI_API_KEY"
requires_openai_auth = false
# codex-mode:end'
    echo "[CODEX] Switched to FreeLLMAPI Router (auto)"
    ;;
  openai)
    if [ -n "${EXISTING}" ]; then
      printf "%s\n" "${EXISTING}" > "${CODEX_CFG}"
    else
      : > "${CODEX_CFG}"
    fi
    chmod 600 "${CODEX_CFG}"
    echo "[CODEX] Switched to Codex Real (OpenAI Sign-in)"
    ;;
  *)
    echo "Usage: $0 {fosta|flyrouter|freellmapi|openai}" >&2
    exit 1
    ;;
esac
