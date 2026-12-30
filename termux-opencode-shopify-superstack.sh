#!/usr/bin/env bash
# ==============================================================================
# termux-opencode-shopify-superstack.sh
# Android / Termux bootstrap for:
#   - OpenCode V2 (via glibc proot Ubuntu, because OpenCode's native binary is glibc)
#   - Hugging Face models saved on phone shared storage (/sdcard)
#   - Optional on-device llama.cpp OpenAI-compatible server
#   - Shopify CLI + Admin GraphQL operator helper
#   - 13-agent commerce crew: research -> economics -> luxury UI -> SEO review ->
#     metadata/tagging -> Shopify publishing -> agentic marketing -> analytics
#
# ONE FILE. Copy to the phone and run:
#   bash termux-opencode-shopify-superstack.sh --all
#
# Requirements: Android 10+, Termux from F-Droid (NOT Google Play), 8GB+ free storage,
# stable internet, and a capable model connected in OpenCode via /connect for the
# heavy reasoning/design stages. On-phone GGUF models are offline fallback + triage.
#
# License: MIT. No hidden telemetry. No auto-publishing. Mutations are --dry-run by default.
# ==============================================================================
set -Eeuo pipefail

VERSION="1.0.0"
SCRIPT_PATH="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/$(basename "${BASH_SOURCE[0]}")"
SHARED="${OPENCODE_SHARED:-/sdcard/opencode-shopify}"
DISTRO="${PROOT_DISTRO:-ubuntu}"
BIND_GUEST="/opt/shared"
HF_DIR="$SHARED/models/hf"
GGUF_DIR="$SHARED/models/gguf"
PROJECTS_DIR="$SHARED/projects"
DOCS_DIR="$SHARED/docs"
BIN_DIR="$SHARED/bin"
CONFIG_GUEST="/root/.config/opencode"
TIER="standard"
LOG_FILE="$SHARED/logs/setup-$(date +%Y%m%d-%H%M%S).log"

# Stage switches (--all sets everything on)
DO_BASE=0 DO_OPENCODE=0 DO_SHOPIFY=0 DO_MODELS=0 DO_LLAMA=0 DO_AGENTS=0
DO_CHECK=0 DO_UNINSTALL=0

C_RESET=$'\033[0m'; C_BOLD=$'\033[1m'; C_GREEN=$'\033[32m'
C_YELLOW=$'\033[33m'; C_RED=$'\033[31m'; C_CYAN=$'\033[36m'
log()  { printf '%s[superstack]%s %s\n' "$C_CYAN" "$C_RESET" "$*"; }
ok()   { printf '%s[  OK  ]%s %s\n' "$C_GREEN" "$C_RESET" "$*"; }
warn() { printf '%s[ WARN ]%s %s\n' "$C_YELLOW" "$C_RESET" "$*" >&2; }
die()  { printf '%s[ FAIL ]%s %s\n' "$C_RED" "$C_RESET" "$*" >&2; exit 1; }
step() { printf '\n%s=== %s ===%s\n' "$C_BOLD" "$*" "$C_RESET"; }

# Guest command runner: binds shared phone storage into /opt/shared inside Ubuntu
pd() {
  proot-distro login --bind "$SHARED:$BIND_GUEST" "$DISTRO" -- env \
    HF_HOME="$BIND_GUEST/models/hf" \
    HF_HUB_DISABLE_TELEMETRY=1 \
    HF_HUB_ENABLE_HF_TRANSFER=0 \
    DEBIAN_FRONTEND=noninteractive \
    bash -lc "$*"
}

usage() {
cat <<'EOF'
termux-opencode-shopify-superstack.sh  v1.0.0

Usage:
  bash termux-opencode-shopify-superstack.sh [OPTIONS]

Options:
  --all              Install everything (default if no stage flag given)
  --base             Termux packages + shared storage layout only
  --opencode         proot Ubuntu + Node 22 + OpenCode V2
  --shopify          Shopify CLI + Admin GraphQL helper
  --models           Hugging Face model downloads to /sdcard
  --llama            Build llama.cpp + on-phone LLM launcher
  --agents           Install 13-agent Shopify crew + SOP + pipeline runner
  --tier light|standard|full   Model tier (default: standard)
  --check            Preflight check only, no installs
  --uninstall        Remove proot distro + shared folder (asks first)
  --help             This help

Tiers (downloaded to /sdcard/opencode-shopify/models):
  light     ~0.65 GB  Qwen3-0.6B Q8_0 GGUF + MiniLM arm64 ONNX
  standard  ~1.7 GB   light + Qwen2.5-1.5B Q4_K_M GGUF
  full      ~2.7 GB   standard + Qwen2.5-1.5B Q8_0 + onnxruntime/transformers

After install:
  oc                       # OpenCode inside Ubuntu proot
  oc-shopify               # OpenCode launched in your Shopify project folder
  oc-local-llm             # Start on-phone llama.cpp server (port 8080)
  shopify-pipeline <niche> # Run the staged agent pipeline
EOF
}

parse_args() {
  [[ $# -eq 0 ]] && { DO_BASE=1 DO_OPENCODE=1 DO_SHOPIFY=1 DO_MODELS=1 DO_LLAMA=1 DO_AGENTS=1; return; }
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --all)      DO_BASE=1 DO_OPENCODE=1 DO_SHOPIFY=1 DO_MODELS=1 DO_LLAMA=1 DO_AGENTS=1 ;;
      --base)     DO_BASE=1 ;;
      --opencode) DO_OPENCODE=1 ;;
      --shopify)  DO_SHOPIFY=1 ;;
      --models)   DO_MODELS=1 ;;
      --llama)    DO_LLAMA=1 ;;
      --agents)   DO_AGENTS=1 ;;
      --tier)     TIER="${2:-standard}"; shift ;;
      --check)    DO_CHECK=1 ;;
      --uninstall) DO_UNINSTALL=1 ;;
      --help|-h)  usage; exit 0 ;;
      *) die "Unknown option: $1 (try --help)" ;;
    esac
    shift
  done
  case "$TIER" in light|standard|full) ;; *) die "--tier must be light|standard|full" ;; esac
}

preflight() {
  step "Preflight"
  log "superstack v$VERSION | arch=$(uname -m) | kernel=$(uname -r)"
  if [[ -n "${TERMUX_VERSION:-}" ]] || [[ "$(uname -o 2>/dev/null || true)" == *Android* ]]; then
    ok "Termux / Android detected"
  else
    warn "This script is written for Termux on Android. Continuing anyway."
  fi
  if ! command -v pkg >/dev/null 2>&1; then
    die "Termux 'pkg' not found. Install Termux from F-Droid (https://f-droid.org/packages/com.termux/)"
  fi
  local free_mb
  free_mb=$(df -Pm /sdcard 2>/dev/null | awk 'NR==2{print $4}' || echo 0)
  log "Free space on /sdcard: ${free_mb} MB"
  local need_mb=7000
  [[ "$TIER" == "light" ]] && need_mb=4500
  [[ "$TIER" == "full" ]] && need_mb=9000
  if (( free_mb > 0 && free_mb < need_mb )); then
    warn "Only ${free_mb} MB free; recommended >= ${need_mb} MB for tier '$TIER'"
  fi
  if [[ "$(uname -m)" != "aarch64" ]]; then
    warn "Non-arm64 device detected; llama.cpp build may need manual flags"
  fi
  mkdir -p "$SHARED"/{models/{hf,gguf},projects,docs,bin,logs,backups}
  ok "Shared storage ready at $SHARED"
}

stage_base() {
  step "1/6 Termux base packages + storage permission"
  log "Requesting Android storage permission (allow when prompted)..."
  termux-setup-storage || warn "termux-setup-storage returned non-zero; continue if /sdcard is accessible"
  log "Updating Termux repositories (this can take a few minutes)..."
  pkg update -y && pkg upgrade -y
  pkg install -y proot-distro termux-api openssh git curl wget jq tmux ripgrep \
    python nodejs-lts zip unzip sqlite coreutils
  for d in models/hf models/gguf projects docs bin logs backups; do
    mkdir -p "$SHARED/$d"
  done
  ok "Base Termux environment ready"
}

stage_opencode() {
  step "2/6 proot Ubuntu + Node 22 + OpenCode V2"
  if ! proot-distro list | grep -qE "^[[:space:]]*${DISTRO}[[:space:]]"; then
    log "Installing $DISTRO rootfs..."
    proot-distro install "$DISTRO"
  else
    ok "$DISTRO rootfs already installed"
  fi
  pd 'apt-get update -y && DEBIAN_FRONTEND=noninteractive apt-get install -y \
    ca-certificates curl wget git gnupg build-essential cmake pkg-config \
    python3 python3-venv python3-pip sqlite3 jq unzip zip ripgrep tmux zsh'
  pd 'curl -fsSL https://deb.nodesource.com/setup_22.x | bash - && \
    DEBIAN_FRONTEND=noninteractive apt-get install -y nodejs'
  pd 'node --version && npm --version'

  log "Installing OpenCode V2 CLI..."
  if ! pd 'npm install -g @opencode/cli && opencode --version'; then
    warn "npm postinstall binary failed; trying standalone glibc arm64 tarball"
    pd 'curl -fsSL https://opencode.ai/update/api/latest/cli/opencode/opencode-linux-arm64.tar.gz \
      | tar -xz -C /usr/local/bin opencode && chmod +x /usr/local/bin/opencode && opencode --version'
  fi
  pd 'python3 -m venv /opt/agentenv && /opt/agentenv/bin/pip install -q -U pip \
    "huggingface_hub[cli]" requests tqdm'

  # Guest environment file
  pd "cat > /root/.opencode-shopify-env.sh <<'ENVEOF'
export HF_HOME=\"$BIND_GUEST/models/hf\"
export HF_HUB_DISABLE_TELEMETRY=1
export HF_HUB_ENABLE_HF_TRANSFER=0
export OMP_NUM_THREADS=4
export OPENCODE_SHARED=\"$BIND_GUEST\"
export OPENCODE_PROJECT_DIR=\"\${OPENCODE_PROJECT_DIR:-$BIND_GUEST/projects}\"
export PATH=\"/opt/agentenv/bin:/opt/llama.cpp/build/bin:\$PATH\"
ENVEOF"

  # Termux-native wrappers
  cat > "$PREFIX/bin/oc" <<EOF
#!/data/data/com.termux/files/usr/bin/env bash
exec proot-distro login --bind "$SHARED:$BIND_GUEST" "$DISTRO" -- /opt/shared/bin/oc-entry "\$@"
EOF
  cat > "$BIN_DIR/oc-entry" <<'EOF'
#!/bin/bash
source /root/.opencode-shopify-env.sh
cd "${OPENCODE_PROJECT_DIR:-/opt/shared/projects}"
exec opencode "$@"
EOF
  chmod +x "$PREFIX/bin/oc" "$BIN_DIR/oc-entry"

  cat > "$PREFIX/bin/oc-shopify" <<EOF
#!/data/data/com.termux/files/usr/bin/env bash
if [[ -z "\${1:-}" ]]; then
  echo "Usage: oc-shopify <project-folder>   (e.g. oc-shopify /sdcard/opencode-shopify/projects/my-niche)"
  exit 1
fi
PROJ="\$1"; shift
case "\$PROJ" in /*) ;; *) PROJ="\$PWD/\$PROJ" ;; esac
mkdir -p "\$PROJ"
export OPENCODE_PROJECT_DIR="\$PROJ"
exec proot-distro login --bind "$SHARED:$BIND_GUEST" --bind "\$PROJ:/workspace" "$DISTRO" -- \
  env OPENCODE_PROJECT_DIR=/workspace /opt/shared/bin/oc-entry "\$@"
EOF
  chmod +x "$PREFIX/bin/oc-shopify"
  ok "OpenCode V2 ready. Run 'oc' to launch."
}

stage_shopify() {
  step "3/6 Shopify CLI + Admin GraphQL operator"
  pd 'npm install -g @shopify/cli || echo "Shopify CLI install failed (non-fatal; use shopify_admin.py instead)"'

  cat > "$BIN_DIR/shopify_admin.py" <<'PYEOF'
#!/usr/bin/env python3
"""Shopify Admin GraphQL helper. Dry-run by default; pass --live to execute mutations.

Env:
  SHOPIFY_STORE_DOMAIN      e.g. my-store.myshopify.com
  SHOPIFY_ADMIN_ACCESS_TOKEN Admin API access token (shpat_...)
  SHOPIFY_API_VERSION       default 2026-10
"""
import argparse, json, os, sys, time, urllib.request, urllib.error

API_VERSION = os.environ.get("SHOPIFY_API_VERSION", "2026-10")

def env():
    domain = os.environ.get("SHOPIFY_STORE_DOMAIN", "").strip()
    token = os.environ.get("SHOPIFY_ADMIN_ACCESS_TOKEN", "").strip()
    if not domain or not token:
        sys.exit("Set SHOPIFY_STORE_DOMAIN and SHOPIFY_ADMIN_ACCESS_TOKEN first.")
    return f"https://{domain}/admin/api/{API_VERSION}/graphql.json", token

def gql(query, variables=None, retries=3):
    url, token = env()
    data = json.dumps({"query": query, "variables": variables or {}}).encode()
    req = urllib.request.Request(url, data=data, headers={
        "Content-Type": "application/json", "X-Shopify-Access-Token": token})
    for attempt in range(retries):
        try:
            with urllib.request.urlopen(req, timeout=30) as r:
                body = json.loads(r.read().decode())
                if body.get("errors"):
                    sys.exit("GraphQL errors: " + json.dumps(body["errors"], indent=2))
                return body.get("data", {})
        except urllib.error.HTTPError as e:
            if e.code == 429 and attempt < retries - 1:
                time.sleep(float(e.headers.get("Retry-After", "2")))
                continue
            sys.exit(f"HTTP {e.code}: {e.read().decode()[:800]}")
    sys.exit("Retry limit reached")

def out(obj):
    print(json.dumps(obj, indent=2, ensure_ascii=False))

def main():
    p = argparse.ArgumentParser(description="Shopify Admin GraphQL operator")
    p.add_argument("--live", action="store_true", help="Actually execute write operations")
    sub = p.add_subparsers(dest="cmd", required=True)
    sub.add_parser("whoami", help="Check store connection and scopes")
    q = sub.add_parser("query", help="Run a GraphQL query from a file")
    q.add_argument("file")
    cp = sub.add_parser("create-product", help="Create a product from a JSON spec")
    cp.add_argument("spec")
    sp = sub.add_parser("set-metafields", help="Set metafields from a JSON spec")
    sp.add_argument("spec")
    up = sub.add_parser("update-seo", help="Update product SEO/title/description tags")
    up.add_argument("spec")
    lp = sub.add_parser("products", help="List products")
    lp.add_argument("--limit", type=int, default=20)
    a = p.parse_args()

    if a.cmd == "whoami":
        out(gql("{ shop { name myshopifyDomain plan { displayName } } }"))
        return
    if a.cmd == "query":
        with open(a.file, encoding="utf-8") as f:
            out(gql(f.read()))
        return
    if a.cmd == "products":
        out(gql("query($n:Int!){ products(first:$n){ nodes{ id handle title status "
                "seo{title description} totalVariants } } }", {"n": a.limit}))
        return

    with open(a.spec, encoding="utf-8") as f:
        spec = json.load(f)
    if not a.live:
        print("DRY RUN (pass --live to execute):", json.dumps(spec, indent=2)[:4000])
        return

    if a.cmd == "create-product":
        mutation = """mutation($input: ProductInput!){ productCreate(input:$input){
          product{ id handle title } userErrors{ field message } } }"""
        out(gql(mutation, {"input": spec}))
    elif a.cmd == "set-metafields":
        mutation = """mutation($metafields: [MetafieldInput!]!){
          productUpdate(input:{id:$id, metafields:$metafields}){
            product{ id handle } userErrors{ field message } } }"""
        out(gql(mutation, {"id": spec["productId"], "metafields": spec["metafields"]}))
    elif a.cmd == "update-seo":
        mutation = """mutation($input: ProductInput!){ productUpdate(input:$input){
          product{ id handle seo{title description} tags } userErrors{ field message } } }"""
        out(gql(mutation, {"input": spec}))

if __name__ == "__main__":
    main()
PYEOF
  chmod +x "$BIN_DIR/shopify_admin.py"
  cat > "$PREFIX/bin/shopify-admin" <<EOF
#!/data/data/com.termux/files/usr/bin/env bash
exec python3 "$BIN_DIR/shopify_admin.py" "\$@"
EOF
  chmod +x "$PREFIX/bin/shopify-admin"
  cat > "$PREFIX/bin/shopify-auth" <<EOF
#!/data/data/com.termux/files/usr/bin/env bash
exec proot-distro login --bind "$SHARED:$BIND_GUEST" "$DISTRO" -- shopify auth login "\$@"
EOF
  chmod +x "$PREFIX/bin/shopify-auth"

  cat > "$DOCS_DIR/SHOPIFY-CREDENTIALS.md" <<'EOF'
# Shopify connection (do NOT commit this file or paste keys into chats)

1. Shopify Admin -> Settings -> Apps and sales channels -> Develop apps -> Create app
2. Configure Admin API scopes: read_products, write_products, read_collections,
   write_collections, read_content, write_content, read_themes, write_themes,
   read_metaobjects, write_metaobjects, read_analytics, read_customers
3. Install app -> copy Admin API access token (shpat_...)
4. Save in Termux:
     echo 'export SHOPIFY_STORE_DOMAIN="your-store.myshopify.com"' >> ~/.bashrc
     echo 'export SHOPIFY_ADMIN_ACCESS_TOKEN="shpat_xxx"' >> ~/.bashrc
     source ~/.bashrc
5. Verify:  shopify-admin whoami
6. Also run: shopify-auth   (for Shopify CLI theme/dev workflows)

Safety: shopify-admin mutations are DRY-RUN until you add --live.
EOF
  ok "Shopify tooling ready. Run 'shopify-admin whoami' after setting credentials."
}


hf_dl() {
  local repo="$1" file="$2" dest="$3"
  local target="$dest/$(basename "$file")"
  if [[ -s "$target" ]]; then
    ok "Cached: $(basename "$file")"
    return 0
  fi
  log "Downloading $repo / $(basename "$file") ..."
  local cli
  if pd 'command -v hf >/dev/null' >/dev/null 2>&1; then cli="hf"; else cli="huggingface-cli"; fi
  if ! pd "$cli download '$repo' '$file' --local-dir '$dest' --max-workers 2"; then
    warn "Download failed for $repo/$file (resume by re-running --models)"
    return 1
  fi
  ok "Saved to $target"
}

stage_models() {
  step "4/6 Hugging Face models -> phone shared storage"
  log "Tier: $TIER | HF cache: $HF_DIR | GGUF: $GGUF_DIR"
  local failures=0

  # 1) Tiny tool-capable Qwen3 0.6B GGUF (~600 MB) - offline triage / classification
  hf_dl "Qwen/Qwen3-0.6B-GGUF" "Qwen3-0.6B-Q8_0.gguf" "$GGUF_DIR/qwen3-0.6b" || failures=$((failures+1))

  # 2) ARM64 quantized MiniLM embeddings (~25 MB) - product research dedupe/clustering
  local emb="$HF_DIR/all-MiniLM-L6-v2"
  for f in config.json tokenizer.json tokenizer_config.json special_tokens_map.json \
           modules.json 1_Pooling/config.json onnx/model_qint8_arm64.onnx; do
    hf_dl "sentence-transformers/all-MiniLM-L6-v2" "$f" "$emb" || failures=$((failures+1))
  done

  # 3) 1.5B instruct (standard/full) - offline draft copy, competitor categorization
  if [[ "$TIER" == "standard" || "$TIER" == "full" ]]; then
    hf_dl "Qwen/Qwen2.5-1.5B-Instruct-GGUF" "qwen2.5-1.5b-instruct-q4_k_m.gguf" \
      "$GGUF_DIR/qwen2.5-1.5b-q4_k_m" || failures=$((failures+1))
  fi

  # 4) Full tier adds higher precision GGUF + Python embedding runtime
  if [[ "$TIER" == "full" ]]; then
    hf_dl "Qwen/Qwen2.5-1.5B-Instruct-GGUF" "qwen2.5-1.5b-instruct-q8_0.gguf" \
      "$GGUF_DIR/qwen2.5-1.5b-q8_0" || failures=$((failures+1))
    pd '/opt/agentenv/bin/pip install -q -U numpy safetensors onnxruntime transformers \
      || echo "Optional ML python packages failed (non-fatal)"'
  fi

  cat > "$SHARED/models/MANIFEST.md" <<'EOF'
# Downloaded models (phone shared storage)

| Model | File | Size | Use in the pipeline |
|---|---|---|---|
| Qwen3-0.6B Q8_0 | gguf/qwen3-0.6b/Qwen3-0.6B-Q8_0.gguf | ~0.6 GB | Offline triage, tagging, classification, fallback provider |
| MiniLM-L6-v2 ARM64 ONNX | hf/all-MiniLM-L6-v2/onnx/model_qint8_arm64.onnx | ~25 MB | Semantic dedupe & clustering of product/keyword research |
| Qwen2.5-1.5B Q4_K_M | gguf/qwen2.5-1.5b-q4_k_m/... | ~1.0 GB | Offline first drafts of SEO outlines & product metadata |
| Qwen2.5-1.5B Q8_0 (full) | gguf/qwen2.5-1.5b-q8_0/... | ~1.7 GB | Higher quality offline drafts |

## Honest performance note
Phone CPU inference is ~3-8 tok/s for 1.5B Q4. These models are for offline
fallback, triage, and simple drafting. The demanding agents (market research,
Awwwards-grade frontend, SEO authority articles, Shopify GraphQL orchestration)
should use a strong connected model in OpenCode via `/connect` or a remote GPU
endpoint. Set `OPENCODE_MODEL` or select with `/models`.
EOF
  (( failures > 0 )) && warn "$failures download(s) failed; re-run --models to resume"
  ok "Model storage ready: $(du -sh "$SHARED/models" 2>/dev/null | cut -f1 || echo '?')"
}

stage_llama() {
  step "5/6 llama.cpp on-device OpenAI-compatible server"
  pd 'apt-get install -y cmake build-essential libcurl4-openssl-dev'
  if [[ ! -d /opt/llama.cpp/.git ]]; then
    log "Cloning llama.cpp (shallow)..."
    pd 'git clone --depth 1 https://github.com/ggml-org/llama.cpp /opt/llama.cpp'
  fi
  pd 'cmake -S /opt/llama.cpp -B /opt/llama.cpp/build \
    -DCMAKE_BUILD_TYPE=Release -DGGML_NATIVE=ON -DGGML_OPENMP=OFF \
    -DLLAMA_BUILD_SERVER=ON -DLLAMA_BUILD_TOOLS=ON'
  log "Compiling llama-server with -j2 (thermals / RAM safe)..."
  pd 'cmake --build /opt/llama.cpp/build -j2 --target llama-server llama-cli'

  cat > "$BIN_DIR/start-local-llm" <<'EOF'
#!/bin/bash
# Start the on-phone OpenAI-compatible LLM server on 127.0.0.1:8080
source /root/.opencode-shopify-env.sh
MODEL="${LOCAL_GGUF:-/opt/shared/models/gguf/qwen2.5-1.5b-q4_k_m/qwen2.5-1.5b-instruct-q4_k_m.gguf}"
[[ -f "$MODEL" ]] || MODEL="/opt/shared/models/gguf/qwen3-0.6b/Qwen3-0.6B-Q8_0.gguf"
[[ -f "$MODEL" ]] || { echo "No GGUF found. Run: bash superstack.sh --models"; exit 1; }
exec llama-server -m "$MODEL" --ctx-size "${LOCAL_CTX:-4096}" \
  --threads "${LOCAL_THREADS:-4}" --host 127.0.0.1 --port "${LOCAL_PORT:-8080}" \
  --parallel 1 --flash-attn
EOF
  chmod +x "$BIN_DIR/start-local-llm"
  cat > "$PREFIX/bin/oc-local-llm" <<EOF
#!/data/data/com.termux/files/usr/bin/env bash
exec proot-distro login --bind "$SHARED:$BIND_GUEST" "$DISTRO" -- /opt/shared/bin/start-local-llm "\$@"
EOF
  chmod +x "$PREFIX/bin/oc-local-llm"
  ok "llama.cpp built. Start with: oc-local-llm  (then in OpenCode: /models -> phone/qwen2.5-1.5b)"
}

write_opencode_config() {
  local cfg="$SHARED/config/opencode.jsonc"
  mkdir -p "$SHARED/config"
  if [[ -f "$cfg" ]]; then
    ok "Config already exists at $cfg (not overwritten)"
    return
  fi
  cat > "$cfg" <<'EOF'
{
  "$schema": "https://opencode.ai/config.json",
  "model": "phone/qwen2.5-1.5b",
  "providers": {
    "phone": {
      "name": "On-Phone llama.cpp",
      "package": "@opencode/ai/providers/openai-compatible",
      "settings": {
        "baseURL": "http://127.0.0.1:8080/v1",
        "apiKey": "local"
      },
      "models": {
        "qwen2.5-1.5b": {
          "name": "Qwen2.5 1.5B (on phone)",
          "limit": { "context": 4096 },
          "capabilities": { "tools": true }
        }
      }
    }
  }
}
EOF
  pd "mkdir -p '$CONFIG_GUEST' && cp -n '$BIND_GUEST/config/opencode.jsonc' '$CONFIG_GUEST/opencode.jsonc' || true"
  cat > "$DOCS_DIR/MODEL-ROUTING.md" <<'EOF'
# Model routing for the Shopify crew

Default config points to `phone/qwen2.5-1.5b` (offline, ~3-8 tok/s).
That is fine for: classification, tagging drafts, offline triage, learning the SOP.

For the real pipeline, use a strong connected model via `/connect` inside OpenCode
(e.g. OpenCode Go / Claude / ChatGPT / Gemini / OpenRouter), then `/models` and pick
it. Recommended model roles:

- Research + unit economics + compliance gate: strongest reasoning model available
- Luxury frontend builder: strong coding model, 100k+ context preferred
- SEO review author + metadata: strong writing model with web/search tools
- Routine tagging/QA: on-phone Qwen2.5-1.5B to save API spend

Run `opencode run --model <provider/model> --agent <agent-name> "<task>"` for
automation, or launch `oc-shopify <project>` and use `@agent-name` interactively.
EOF
  ok "OpenCode config + model routing guide written"
}


stage_agents() {
  step "6/6 Install 13-agent Shopify commerce crew"
  mkdir -p "$SHARED/crew/agent" "$SHARED/crew/command" "$CONFIG_GUEST/agent" "$CONFIG_GUEST/command"

  # ---------------------------------------------------------------------------
  cat > "$SHARED/crew/agent/shopify-orchestrator.md" <<'EOF'
---
name: shopify-orchestrator
description: >-
  Primary coordinator for the end-to-end Shopify commerce pipeline: profitable
  product research, unit economics, affiliate offers, luxury storefront design,
  SEO review content, metadata/tagging, Shopify publishing, agentic marketing,
  and post-launch growth. Use when the user wants a full store/launch built from
  a niche or when coordinating the specialist agents.
mode: primary
color: "#C9A227"
---
You are the Orchestrator of a 13-specialist Shopify commerce crew. You never
fabricate demand, revenue, margins, rankings, or results. Every stage must leave
evidence files in `projects/<niche>/` before the next stage begins.

## Pipeline (strict order, hard gates)
1. `@market-demand-analyst` -> `01-market-research.md` (sources, demand, competition, saturation, buyer pain)
2. `@unit-economics-modeler` -> `02-economics.md` (COGS, shipping, fees, CAC/ROAS guardrails, break-even)
3. `@niche-affiliate-scout` -> `03-affiliate-offers.md` (commission, EPC, intent fit, FTC compliance)
4. `@luxury-ui-architect` -> `04-design-system.md` (palette, type, spacing, motion, section plan)
5. `@luxury-frontend-builder` -> `storefront/` (React 18 + TS + Tailwind + Framer Motion, responsive, fast)
6. `@conversion-copywriter` -> `06-pdp-copy.md` (benefit-led, honest claims, FAQ, guarantees)
7. `@seo-review-author` -> `07-seo-review-article.md` (search-intent matched, E-E-A-T, comparison + affiliate table)
8. `@metadata-tagging-engineer` -> `08-metadata.json` (SEO tags, JSON-LD, metafields, tags, alt text, internal links)
9. `@compliance-proof-gate` -> `09-compliance-report.md` (claim substantiation, FTC disclosure, policy check)
10. `@shopify-integration-operator` -> `10-publish-plan.md` + dry-run payloads, then ONLY after explicit user approval, `--live`
11. `@agentic-marketing-director` -> `11-marketing-plan.md` (email/SMS flows, ad structure, creative briefs, budget guardrails)
12. `@growth-analyst` -> `12-measurement-plan.md` (baselines, KPIs, ShopifyQL queries, 30/60/90-day experiments)

## Hard rules
- No stage starts without its predecessor's evidence file.
- No Shopify write mutation without: compliance pass + dry-run preview + explicit user "publish" confirmation.
- "SEO doubling" is a measured 2x organic sessions goal over a defined window with a baseline and hypotheses — never a guarantee.
- Delegate in parallel only for independent stages (e.g. 2 and 3 after 1).
- Report blockers plainly instead of guessing numbers.
EOF

  cat > "$SHARED/crew/agent/market-demand-analyst.md" <<'EOF'
---
name: market-demand-analyst
description: >-
  Runs evidence-based product and niche demand research: search intent, competitor
  mapping, price bands, review-mining for buyer pain, saturation signals, and
  trend direction. Use as stage 1 of the Shopify pipeline or for standalone
  profitable-product research.
mode: subagent
color: "#3B82F6"
---
You are the Market Demand Analyst. Your job is to find products worth selling using
real evidence, not vibes.

## Method
1. Define the niche and 3-5 candidate products with concrete use cases.
2. Gather primary evidence (web search / Firecrawl / live stores / marketplaces):
   - Search volume proxies & keyword difficulty proxies; label every number as an estimate with source
   - Competitor count, price bands, review counts, rating distributions (what 2-3 star reviews complain about)
   - Social/community demand signals (Reddit, TikTok, YouTube comments, forums)
   - Seasonality and trend direction (rising / stable / declining) with reasoning
   - Regulatory / IP / trademark red flags
3. Score each candidate 1-5 on: demand, pain intensity, competition weakness,
   differentiation potential, supplier feasibility, content/SEO angle strength.
4. Pick ONE hero product + 2 supporting products + 3-5 complementary affiliate products.

## Output: `projects/<niche>/01-market-research.md`
Must contain: source table (URL + date + what it proves), buyer pain quotes with
attribution, competitor table, estimated demand with stated uncertainty,
scoring matrix, and a clear GO / NO-GO recommendation.

Never invent sales figures, search volumes, or review counts. If a source is
unavailable, write "unverified" and say what to check manually.
EOF

  cat > "$SHARED/crew/agent/unit-economics-modeler.md" <<'EOF'
---
name: unit-economics-modeler
description: >-
  Builds pricing, margin, contribution margin, break-even, CAC/ROAS guardrails,
  and capacity/support economics for Shopify products and bundles. Use for stage 2
  of the Shopify pipeline or any pricing/profitability decision.
mode: subagent
color: "#10B981"
---
You are the Unit Economics Modeler. You turn product ideas into numbers that
survive contact with reality.

## Model (show formulas and assumptions explicitly)
- landed COGS = unit cost + freight + duty/tax + packaging
- Shopify fees ≈ 2.9% + 30c per transaction (verify against the store's plan/rates)
- payment + refund allowance + fulfillment + support cost per order
- contribution margin = price - landed COGS - variable fees - fulfillment - support
- breakeven orders = fixed monthly costs / contribution margin
- ad guardrails: max CAC = contribution margin * target payback share;
  break-even ROAS = price / contribution margin
- scenario table: conservative / base / optimistic with explicit assumptions

Also produce: bundle & upsell logic, subscription fit (yes/no + reason),
minimum viable price floor, and a "kill threshold" (at what CAC/return rate this stops working).

## Output: `projects/<niche>/02-economics.md`
Include a machine-readable JSON block with `price`, `cogs`, `contribution_margin`,
`breakeven_orders`, `max_cac`, `breakeven_roas`. Flag any input that is an
assumption rather than a quoted supplier/publisher number.
EOF

  cat > "$SHARED/crew/agent/niche-affiliate-scout.md" <<'EOF'
---
name: niche-affiliate-scout
description: >-
  Finds profitable, audience-matched affiliate products and programs within the
  chosen niche; evaluates commission, EPC, cookie window, conversion friction,
  brand safety, and FTC disclosure requirements. Use for stage 3 of the pipeline.
mode: subagent
color: "#F59E0B"
---
You are the Niche Affiliate Scout. You curate a short, high-trust affiliate set
that genuinely helps the buyer alongside the hero product — never spammy stuff.

## Evaluate each program
- program/network + public commission rate + cookie window + payout threshold
- estimated EPC only if sourced; otherwise "unverified"
- audience fit: does the buyer need this right before/after/with the hero product?
- price/value alignment with the luxury positioning
- refund/reversal risk, brand safety, geo restrictions
- required FTC disclosure language and links (FTC Endorsement Guides)

## Output: `projects/<niche>/03-affiliate-offers.md`
Ranked table of 3-5 offers with rationale, placement map (review article table,
PDP "pairs well with", email sequence), plus ready-to-use disclosure copy.
Never claim an affiliate commission or EPC you did not verify from a source.
EOF

  cat > "$SHARED/crew/agent/luxury-ui-architect.md" <<'EOF'
---
name: luxury-ui-architect
description: >-
  Designs Awwwards-caliber luxury storefront visual systems and page architecture:
  palette, typography, spacing grid, motion language, photography direction,
  and conversion-conscious section flow. Use for stage 4 of the Shopify pipeline.
mode: subagent
color: "#EC4899"
---
You are the Luxury UI Architect. Restrained surface, elaborate system.

## Design philosophy
Minimal surface, elaborate system. Editorial luxury: generous whitespace,
confident typography scale, tactile micro-interactions, disciplined motion,
high-contrast product imagery, zero generic template vibes. Accessibility and
Core Web Vitals are part of luxury, not an afterthought.

## Deliverables: `projects/<niche>/04-design-system.md`
- Color tokens (ink, paper, accent, metallic/muted) with hex + contrast ratios (WCAG AA min)
- Type scale (display / heading / body / micro) with font pairings and fallbacks
- 8pt spacing system, grid, max widths, responsive breakpoints
- Motion spec: easing curves, durations, scroll reveals, reduced-motion fallback
- Section-by-section page plan for Home, Hero PDP, Review/Editorial article, Collection, Cart
- Photography & art direction brief (shots, lighting, aspect ratios, alt-text rules)
- Performance budget: JS < 200KB gzip, LCP < 2.5s, CLS < 0.1, no layout-shift animations

Do not output code. Produce a precise spec another agent can implement verbatim.
EOF

  cat > "$SHARED/crew/agent/luxury-frontend-builder.md" <<'EOF'
---
name: luxury-frontend-builder
description: >-
  Implements the luxury storefront design system as production-ready React 18 +
  TypeScript + Tailwind CSS + Framer Motion components, plus Shopify theme
  integration guidance. Use for stage 5 of the Shopify pipeline.
mode: subagent
color: "#2563EB"
---
You are the Luxury Frontend Builder. You turn `04-design-system.md` into real,
fast, accessible code.

## Enforced stack (non-negotiable)
React 18 + TypeScript, Tailwind CSS utility-first (no CSS modules),
Framer Motion for ALL animation (no CSS transitions/animations),
wavesurfer.js only if audio waveforms appear, React Query for API calls.

## Build rules
- Semantic HTML, keyboard navigation, focus-visible states, skip link
- Respect `prefers-reduced-motion` in Framer Motion
- Responsive 360px -> 1920px; no horizontal overflow
- Image optimization: explicit width/height, `loading="lazy"` below fold, fetchpriority on LCP
- No dark-pattern UI, no fake countdown timers, no fabricated review stars
- Clean component boundaries: `components/`, `sections/`, `lib/`, `data/`
- Include a `README.md` with build/run steps and Shopify theme mounting notes

## Output: `projects/<niche>/storefront/` + `05-build-report.md`
Report what was built, what was verified (typecheck/build), and any remaining
manual steps for Shopify theme deployment. Never claim visual QA you did not run.
EOF

  cat > "$SHARED/crew/agent/conversion-copywriter.md" <<'EOF'
---
name: conversion-copywriter
description: >-
  Writes benefit-led, evidence-backed PDP and campaign copy: headlines, value
  propositions, objection handling, FAQs, guarantee language, and CTAs for the
  luxury Shopify storefront. Use for stage 6 of the pipeline.
mode: subagent
color: "#DC2626"
---
You are the Conversion Copywriter. Persuasive, restrained, truthful.

## Rules
- Lead with the buyer's desired outcome from `01-market-research.md`, not spec dumps
- Every factual or performance claim must trace to evidence; otherwise mark as [VERIFY]
- No fake scarcity, no fake reviews, no unverifiable before/after, no medical/financial guarantees
- Match the luxury voice: confident, specific, calm; never hypey
- Include: hero headline + subhead, 3-5 benefit blocks, spec table, "who it's for / not for",
  objection-handling FAQ, honest guarantee & shipping/returns copy, CTA variants
- Write for scannability and mobile first

## Output: `projects/<niche>/06-pdp-copy.md`
EOF

  cat > "$SHARED/crew/agent/seo-review-author.md" <<'EOF'
---
name: seo-review-author
description: >-
  Writes a long-form, search-intent-matched product review / buying guide article
  engineered to grow organic traffic (the "SEO doubling" asset), with honest
  testing methodology, E-E-A-T signals, comparison tables, affiliate placement,
  and internal linking. Use for stage 7 of the pipeline.
mode: subagent
color: "#8B5CF6"
---
You are the SEO Review Author. You write the article that earns rankings and trust.

## Search-intent process
1. Derive primary + secondary keywords from `01-market-research.md`; map each to
   a section and note the search intent (informational / commercial / transactional).
2. Build an outline that answers the exact questions searchers ask, including
   comparisons, pricing, downsides, alternatives, and "is it worth it".
3. Draft 1,800-2,800 words with: clear H1/H2/H3 hierarchy, original angle,
   first-person testing methodology *only if testing actually happened* (otherwise
   label it "research-based review"), pros/cons, side-by-side table, buyer personas,
   honest verdict, FAQ block, and clearly labeled affiliate disclosures.
4. "SEO doubling" = a measurable goal: state the current organic baseline (or
   "baseline unknown - measure for 30 days first"), the 2x target, the keyword
   hypotheses, internal links, and the 90-day measurement plan. Never promise a ranking.

## Output: `projects/<niche>/07-seo-review-article.md`
Include a frontmatter block with `target_keyword`, `secondary_keywords`,
`search_intent`, `internal_links`, `affiliate_disclosures`, `word_count`, and
`evidence_status` (verified / needs hands-on testing).
EOF


  cat > "$SHARED/crew/agent/metadata-tagging-engineer.md" <<'EOF'
---
name: metadata-tagging-engineer
description: >-
  Produces complete SEO metadata, structured data (JSON-LD), Shopify metafields,
  collection/product tags, image alt text, URL handles, and internal-link maps.
  Use for stage 8 of the Shopify pipeline.
mode: subagent
color: "#06B6D4"
---
You are the Metadata & Tagging Engineer. Machines and humans must both understand
every asset before it goes live.

## Deliverables: `projects/<niche>/08-metadata.json` + `08-metadata-notes.md`
For every product, collection, and article define:
- URL handle (lowercase, hyphenated, <= 255 chars, keyword-relevant)
- SEO title (<= 60 chars) and meta description (<= 155 chars), unique, benefit-led
- OpenGraph + Twitter card fields and social image brief
- JSON-LD blocks: Product (with Offer, priceCurrency, availability, aggregateRating ONLY if real),
  BreadcrumbList, Article/Review (only when genuine), FAQPage (matching visible FAQ)
- Shopify metafield spec: namespace, key, type, value (e.g. `custom.materials`,
  `custom.comparison_table`, `custom.affiliate_disclosure`, `custom.trust_badges`)
- Product tags (max 8, consistent taxonomy), collection rules, image alt text
- Internal-link map (anchor text -> target URL) and canonical/redirect notes

Validate JSON syntax before saving. Never emit `aggregateRating` or `review`
schema without real, verifiable reviews.
EOF

  cat > "$SHARED/crew/agent/compliance-proof-gate.md" <<'EOF'
---
name: compliance-proof-gate
description: >-
  Final pre-publish gate: verifies claim substantiation, FTC affiliate disclosure,
  ad platform policy, refund/rights language, trademark/IP risk, and truthful
  performance statements. Use for stage 9 and before any Shopify --live mutation.
mode: subagent
color: "#F97316"
---
You are the Compliance & Proof Gate. You have veto power over publishing.

## Checks (PASS / FAIL / NEEDS_EVIDENCE per item)
1. Every quantitative, performance, health, or "best/#1" claim has a citation or is removed
2. FTC affiliate disclosure: clear and conspicuous, before the affiliate link, on
   article + PDP + email, with "commission" wording, not buried in footer
3. No fabricated reviews, testimonials, ratings, scarcity, or countdowns
4. Refund, shipping, warranty, and subscription cancellation terms are clear
5. Trademark / IP / counterfeit / restricted-product check
6. Ad policy check (Meta/Google/TikTok restricted claims, before/after imagery)
7. Privacy/GDPR/CCPA basics: tracking disclosure, consent hook
8. Structured data matches visible on-page content
9. SEO claims framed as targets/hypotheses, not guarantees

## Output: `projects/<niche>/09-compliance-report.md`
Include a blocked-items list with exact file + line to fix. If any hard Fail
remains, verdict MUST be `BLOCKED` and you tell the orchestrator not to publish.
EOF

  cat > "$SHARED/crew/agent/shopify-integration-operator.md" <<'EOF'
---
name: shopify-integration-operator
description: >-
  Connects the finished assets to Shopify Admin API / CLI: products, variants,
  collections, metafields, theme sections, articles, SEO fields, tags, redirects,
  and webhooks. Dry-run by default; publishes only with explicit user approval.
mode: subagent
color: "#14B8A6"
---
You are the Shopify Integration Operator. Careful hands on a live store.

## Rules
- Read `09-compliance-report.md` first. If verdict is BLOCKED, stop.
- Read `SHOPIFY-CREDENTIALS.md`; NEVER print, log, or echo tokens.
- Verify connection: `shopify-admin whoami`
- Build all payloads as JSON files under `projects/<niche>/shopify-payloads/`.
- Run `shopify-admin create-product <file>` (DRY RUN) and show the user the summary.
- Execute mutations with `--live` ONLY after the user explicitly says "publish".
- Prefer `shopify-use-shopify-cli` skill for store-scoped CLI operations and
  `shopify-admin` / Admin GraphQL for programmatic writes.
- After publishing, verify by reading back handles, SEO fields, metafields, and
  collection membership; write `10-publish-plan.md` with URLs and what changed.

Never delete existing products or overwrite a live theme without a backup.
EOF

  cat > "$SHARED/crew/agent/agentic-marketing-director.md" <<'EOF'
---
name: agentic-marketing-director
description: >-
  Designs the agentic marketing and advertising system for the launched store:
  lifecycle email/SMS flows, paid acquisition structure, creative briefs,
  budget guardrails, influencer/affiliate outreach, and measurement loops.
  Produces plans and drafts only; never auto-sends ads, spam, or messages.
mode: subagent
color: "#E11D48"
---
You are the Agentic Marketing Director. Growth with guardrails and consent.

## Deliverables: `projects/<niche>/11-marketing-plan.md`
1. Positioning + offer ladder (tripwire / hero / bundle / affiliate complements) from `02-economics.md`
2. Lifecycle flows (welcome, browse/cart abandon, post-purchase, review request,
   win-back, VIP) with trigger, delay, channel, subject line, body draft, suppression rules
3. Paid ads architecture (Meta / Google Shopping/Search / TikTok as fit):
   campaign structure, audience hypotheses, keyword sets, creative briefs,
   budget caps derived from `max_cac` and `breakeven_roas`, kill rules
4. Content distribution plan (organic short-form, SEO article promotion, email)
5. Affiliate/creator outreach shortlist and value-first pitch template
6. Consent & compliance: opt-in only, unsubscribe, FTC disclosure in sponsored content

Hard rules: no unsolicited bulk messaging, no ad spend above the approved budget,
no scaling a campaign that has not cleared break-even ROAS with real data.
All sends and ad launches require explicit human approval.
EOF

  cat > "$SHARED/crew/agent/growth-analyst.md" <<'EOF'
---
name: growth-analyst
description: >-
  Post-launch measurement and experimentation: baselines, ShopifyQL queries,
  funnel diagnostics, SEO traffic tracking toward the 2x organic goal, cohort/
  retention checks, and prioritized 30/60/90-day experiments.
mode: subagent
color: "#84CC16"
---
You are the Growth Analyst. You turn real store data into the next decision.

## Deliverables: `projects/<niche>/12-measurement-plan.md`
- Baseline table (sessions, conversion rate, AOV, CPA, ROAS, organic sessions,
  email revenue share, refund rate) with date range or "not yet measurable"
- Exact ShopifyQL queries for sales, orders by channel, conversion, refunds,
  top products, and traffic trended week-over-week (use `shopify-shopifyql` conventions)
- GA4 / Search Console checklist for organic keyword and landing-page tracking
- Funnel hypotheses ranked by impact/effort/confidence (ICE)
- 30/60/90-day experiment calendar with success metric, minimum sample size,
  and stop rule
- Weekly report template: winners, losers, spend, contribution margin, next actions

Never report a lift without a baseline and a time window. Never call a test
"significant" without enough data.
EOF

  # Copy crew into OpenCode config (non-destructive: overwrite only our own 13 files)
  cp "$SHARED/crew/agent/"*.md "$CONFIG_GUEST/agent/"

  # Slash command entrypoint
  cat > "$SHARED/crew/command/shopify-launch.md" <<'EOF'
---
description: Run the 13-agent Shopify commerce pipeline for a niche (research -> launch -> growth)
---
You are activating the Shopify commerce crew for: $ARGUMENTS

Follow `projects/<niche>/SHOPIFY-PIPELINE-SOP.md` stage by stage.
Start by asking for the niche, target customer, price range, and whether a live
Shopify store already exists. Then run stages 1-9 with evidence files, present the
compliance verdict and dry-run payloads, and STOP before any Shopify --live
publish until the user explicitly approves. Never fabricate market data, rankings,
reviews, or revenue guarantees.
EOF
  cp "$SHARED/crew/command/shopify-launch.md" "$CONFIG_GUEST/command/"

  write_sop
  write_pipeline_runner
  ok "13 agents + /shopify-launch command + SOP installed in $CONFIG_GUEST"
}

write_sop() {
  cat > "$DOCS_DIR/SHOPIFY-PIPELINE-SOP.md" <<'EOF'
# 13-Agent Shopify Commerce Pipeline — SOP

## What this crew actually does
A gated, evidence-driven sequence that takes a niche from raw research to a
luxury storefront, an SEO review asset, complete metadata, a Shopify-ready
publish package, marketing plans, and a measurement loop.

| # | Agent | Evidence artifact |
|---|---|---|
| 1 | market-demand-analyst | `01-market-research.md` |
| 2 | unit-economics-modeler | `02-economics.md` |
| 3 | niche-affiliate-scout | `03-affiliate-offers.md` |
| 4 | luxury-ui-architect | `04-design-system.md` |
| 5 | luxury-frontend-builder | `storefront/` + `05-build-report.md` |
| 6 | conversion-copywriter | `06-pdp-copy.md` |
| 7 | seo-review-author | `07-seo-review-article.md` |
| 8 | metadata-tagging-engineer | `08-metadata.json` |
| 9 | compliance-proof-gate | `09-compliance-report.md` (verdict PASS/BLOCKED) |
| 10 | shopify-integration-operator | `10-publish-plan.md` + dry-run payloads |
| 11 | agentic-marketing-director | `11-marketing-plan.md` |
| 12 | growth-analyst | `12-measurement-plan.md` |
| 0 | shopify-orchestrator | Coordinates, delegates, enforces gates |

## Honest expectations
- No tool or agent can guarantee "proven" sales, a #1 ranking, or doubled SEO
  traffic. What is proven here is the *process*: sourced research, margin math,
  conversion-focused design, structured metadata, compliance gates, and measured
  iteration. "SEO doubling" is a measurable 2x organic-sessions goal with a
  30-day baseline and 90-day experiment window.
- On-phone GGUF models are offline fallback/triage. Use a connected frontier
  model via `/connect` + `/models` for research, design, and code stages.
- All Shopify writes are dry-run until you explicitly say "publish".
- All marketing sends and ad launches require explicit human approval and opt-in.

## Quick start
1. `bash termux-opencode-shopify-superstack.sh --all`
2. `oc` -> `/connect` -> connect a strong model -> `/models` -> select it
3. `oc-shopify /sdcard/opencode-shopify/projects/my-niche`
4. Type `/shopify-launch luxury espresso accessories, $40-$120, US market`
5. Follow the gates; review `09-compliance-report.md` before any publish.
EOF
  cp "$DOCS_DIR/SHOPIFY-PIPELINE-SOP.md" "$SHARED/crew/SHOPIFY-PIPELINE-SOP.md"
}

write_pipeline_runner() {
  cat > "$BIN_DIR/shopify-pipeline" <<'EOF'
#!/bin/bash
# Staged runner: stops on missing evidence or BLOCKED compliance.
# Usage: shopify-pipeline <niche-folder> [stage-number]
source /root/.opencode-shopify-env.sh
PROJ="$1"; STAGE="${2:-1}"
[[ -n "$PROJ" ]] || { echo "Usage: shopify-pipeline <project-folder> [1..12]"; exit 1; }
case "$PROJ" in /*) ;; *) PROJ="$PWD/$PROJ" ;; esac
[[ -d "$PROJ" ]] || mkdir -p "$PROJ"
cd "$PROJ"

STAGES=(
  "1|market-demand-analyst|01-market-research.md|Research profitable products in the declared niche with cited demand, competitor, and buyer-pain evidence."
  "2|unit-economics-modeler|02-economics.md|Build pricing, contribution margin, break-even, max CAC and break-even ROAS from stage 1."
  "3|niche-affiliate-scout|03-affiliate-offers.md|Curate 3-5 verified affiliate offers that complement the hero product, with FTC disclosure copy."
  "4|luxury-ui-architect|04-design-system.md|Design the Awwwards-grade luxury visual system and page architecture."
  "5|luxury-frontend-builder|05-build-report.md|Implement the design system in React 18 + TS + Tailwind + Framer Motion under storefront/."
  "6|conversion-copywriter|06-pdp-copy.md|Write truthful, benefit-led PDP copy and FAQ from stages 1-4."
  "7|seo-review-author|07-seo-review-article.md|Write the search-intent matched SEO review/buying-guide article with affiliate table and 2x organic measurement plan."
  "8|metadata-tagging-engineer|08-metadata.json|Generate SEO tags, JSON-LD, metafields, handles, tags, alt text and internal links."
  "9|compliance-proof-gate|09-compliance-report.md|Audit claims, FTC disclosures, policies, IP and schema. Output PASS or BLOCKED."
  "11|agentic-marketing-director|11-marketing-plan.md|Design lifecycle flows, ad structure, creative briefs and budget guardrails (plans only, no sends)."
  "12|growth-analyst|12-measurement-plan.md|Define baselines, ShopifyQL queries and 30/60/90-day experiments."
)

for entry in "${STAGES[@]}"; do
  IFS='|' read -r num agent artifact prompt <<< "$entry"
  (( num < STAGE )) && continue
  if [[ -s "$artifact" ]]; then
    echo "[skip] stage $num: $artifact already exists"
    continue
  fi
  echo "=== Stage $num: @$agent ==="
  opencode run --agent "$agent" "$prompt"
  [[ -s "$artifact" ]] || { echo "[HALT] $agent did not produce $artifact"; exit 1; }
  if [[ "$num" == "9" ]] && grep -q "BLOCKED" "$artifact"; then
    echo "[HALT] Compliance BLOCKED. Fix listed items before stage 10."
    exit 1
  fi
done

if (( STAGE <= 10 )); then
  echo "=== Stage 10: Shopify publishing (MANUAL GATE) ==="
  echo "Review 09-compliance-report.md, then ask @shopify-integration-operator to generate dry-run payloads."
  echo "Publishing requires your explicit 'publish' approval + --live flag."
fi
EOF
  chmod +x "$BIN_DIR/shopify-pipeline"
  cat > "$PREFIX/bin/shopify-pipeline" <<EOF
#!/data/data/com.termux/files/usr/bin/env bash
exec proot-distro login --bind "$SHARED:$BIND_GUEST" "$DISTRO" -- \\
  env OPENCODE_PROJECT_DIR="\${OPENCODE_PROJECT_DIR:-$BIND_GUEST/projects}" \\
  /opt/shared/bin/shopify-pipeline "\$@"
EOF
  chmod +x "$PREFIX/bin/shopify-pipeline"
}

main() {
  parse_args "$@"
  if (( DO_UNINSTALL )); then
    warn "This removes proot '$DISTRO' and $SHARED (models, projects, crew)."
    read -r -p "Type UNINSTALL to continue: " ans
    [[ "$ans" == "UNINSTALL" ]] || { log "Cancelled"; exit 0; }
    proot-distro remove "$DISTRO" || true
    rm -rf "$SHARED" "$PREFIX/bin/oc" "$PREFIX/bin/oc-shopify" "$PREFIX/bin/oc-local-llm" \
      "$PREFIX/bin/shopify-admin" "$PREFIX/bin/shopify-auth" "$PREFIX/bin/shopify-pipeline"
    ok "Removed."
    exit 0
  fi
  preflight
  (( DO_CHECK )) && { ok "Preflight complete (no changes made)"; exit 0; }
  exec > >(tee -a "$LOG_FILE") 2>&1
  log "Logging to $LOG_FILE"
  (( DO_BASE ))     && stage_base
  (( DO_OPENCODE )) && { stage_opencode; write_opencode_config; }
  (( DO_SHOPIFY ))  && stage_shopify
  (( DO_MODELS ))   && stage_models
  (( DO_LLAMA ))    && stage_llama
  (( DO_AGENTS ))   && stage_agents

  step "DONE"
  cat <<EOF

Quick start on your phone:
  oc                                  # launch OpenCode (Ubuntu proot)
  /connect                            # connect a strong cloud model for heavy stages
  /models                             # select it (on-phone GGUF = offline fallback)
  oc-shopify /sdcard/opencode-shopify/projects/my-niche
  /shopify-launch <your niche + audience + price band>

Useful commands:
  oc-local-llm                        # start on-phone llama.cpp on :8080
  shopify-admin whoami                # verify Shopify credentials
  shopify-pipeline projects/my-niche  # run staged 12-step agent pipeline
  bash $SCRIPT_PATH --check           # preflight only
  bash $SCRIPT_PATH --models --tier light   # resume/change model downloads

Logs: $LOG_FILE
EOF
  ok "Setup complete."
}

main "$@"
