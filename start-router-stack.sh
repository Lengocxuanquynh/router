#!/usr/bin/env bash
set -euo pipefail

export PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"

# Never inherit stale/ephemeral local proxy or custom CA env vars
unset HTTP_PROXY HTTPS_PROXY ALL_PROXY http_proxy https_proxy all_proxy PROXY_URL
unset SSL_CERT_FILE NODE_EXTRA_CA_CERTS CURL_CA_BUNDLE AWS_CA_BUNDLE REQUESTS_CA_BUNDLE GRPC_DEFAULT_SSL_ROOTS_FILE_PATH npm_config_cafile
export NODE_EXTRA_CA_CERTS="/etc/ssl/cert.pem"

ROOT_DIR="/Users/chloe/Documents/Project/router"
LOG_DIR="${ROOT_DIR}/.logs"
mkdir -p "${LOG_DIR}" && chmod 700 "${LOG_DIR}"

# Inject Keychain API key & NO_PROXY into macOS GUI session so VS Code Codex picks it up
if UNI_KEY="$(/usr/bin/security find-generic-password -a "$USER" -s "freellmapi-unified-api-key" -w 2>/dev/null)"; then
  if [ -n "${UNI_KEY}" ]; then
    /bin/launchctl setenv FREELLMAPI_API_KEY "${UNI_KEY}" || true
  fi
fi
/bin/launchctl setenv NO_PROXY "127.0.0.1,localhost" || true

# Auto-heal ~/.codex/config.toml if Codex extension ever wipes the freellmapi provider block
CODEX_CFG="${HOME}/.codex/config.toml"
if [ ! -f "${CODEX_CFG}" ] || ! grep -q '\[model_providers\.freellmapi\]' "${CODEX_CFG}"; then
  mkdir -p "${HOME}/.codex"
  EXISTING=""
  [ -f "${CODEX_CFG}" ] && EXISTING="$(cat "${CODEX_CFG}")"
  cat > "${CODEX_CFG}" <<'EOF'
# freellmapi:start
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
# freellmapi:end

EOF
  if [ -n "${EXISTING}" ]; then
    printf "%s\n" "${EXISTING}" >> "${CODEX_CFG}"
  fi
  chmod 600 "${CODEX_CFG}"
fi

start_9router() {
  if /usr/sbin/lsof -iTCP:20128 -sTCP:LISTEN >/dev/null 2>&1; then
    echo "[OK] 9router already listening on 127.0.0.1:20128"
    return
  fi
  echo "[START] Launching 9router on 127.0.0.1:20128..."
  (
    cd "${ROOT_DIR}/9router-master"
    set -a
    source .env
    set +a
    nohup /opt/homebrew/bin/bun ./.next/standalone/custom-server.js </dev/null >"${LOG_DIR}/9router.log" 2>&1 &
    echo $! > "${LOG_DIR}/9router.pid"
  )
}

start_freellmapi() {
  if /usr/sbin/lsof -iTCP:3001 -sTCP:LISTEN >/dev/null 2>&1; then
    echo "[OK] freellmapi already listening on 127.0.0.1:3001"
    return
  fi
  echo "[START] Launching freellmapi on 127.0.0.1:3001..."
  (
    cd "${ROOT_DIR}/freellmapi-main"
    set -a
    source .env
    set +a
    nohup /opt/homebrew/bin/node server/dist/index.js </dev/null >"${LOG_DIR}/freellmapi.log" 2>&1 &
    echo $! > "${LOG_DIR}/freellmapi.pid"
  )
}

start_9router
start_freellmapi

sleep 2
echo "=== STATUS ==="
/usr/bin/curl --noproxy '*' -sS http://127.0.0.1:20128/api/health && echo "  <- 9router (http://127.0.0.1:20128)"
/usr/bin/curl --noproxy '*' -sS http://127.0.0.1:3001/livez && echo "  <- freellmapi (http://127.0.0.1:3001)"
