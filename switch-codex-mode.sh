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
    // Split into root keys (before first [table]) and table sections
    const firstTableIdx = t.search(/^\s*\[/m);
    let rootPart = firstTableIdx === -1 ? t : t.slice(0, firstTableIdx);
    const tablesPart = firstTableIdx === -1 ? "" : t.slice(firstTableIdx);
    // Strip managed root keys so they never get swallowed into [model_providers.*]
    rootPart = rootPart.replace(/^(model|model_provider|model_reasoning_effort|approval_policy|sandbox_mode|model_context_window|model_auto_compact_token_limit|tool_output_token_limit)\s*=.*\n?/gm, "");
    const combined = [rootPart.trim(), tablesPart.trim()].filter(Boolean).join("\n\n");
    process.stdout.write(combined);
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

AUTH_FILE="${HOME}/.codex/auth.json"
AUTH_BAK="${HOME}/.codex/auth.json.openai.bak"

stash_openai_auth() {
  if [ -f "${AUTH_FILE}" ]; then
    mv "${AUTH_FILE}" "${AUTH_BAK}"
    chmod 600 "${AUTH_BAK}"
  fi
}

restore_openai_auth() {
  if [ ! -f "${AUTH_FILE}" ] && [ -f "${AUTH_BAK}" ]; then
    mv "${AUTH_BAK}" "${AUTH_FILE}"
    chmod 600 "${AUTH_FILE}"
  fi
}

case "${MODE}" in
  fosta)
    stash_openai_auth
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
    stash_openai_auth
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
    stash_openai_auth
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
    restore_openai_auth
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
