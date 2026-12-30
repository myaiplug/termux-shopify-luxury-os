#!/usr/bin/env bash
# ==============================================================================
# install-luxury-os.sh — upgrade for the Termux OpenCode Shopify crew
#
# Adds: citation-backed evidence registry, scoring/audit engine, 4 specialist
# agents, and non-destructive orchestrator upgrade.
#
# Run from the folder containing this script:
#   bash install-luxury-os.sh                       # auto-detect Termux / local
#   bash install-luxury-os.sh --shared /sdcard/opencode-shopify \
#                             --config /root/.config/opencode
# ==============================================================================
set -Eeuo pipefail

SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SHARED="" CONFIG="" PREFIX_BIN=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --shared) SHARED="${2:?}"; shift ;;
    --config) CONFIG="${2:?}"; shift ;;
    --help)   sed -n '2,12p' "$0"; exit 0 ;;
    *) echo "Unknown option: $1"; exit 1 ;;
  esac
  shift
done

if [[ -n "${TERMUX_VERSION:-}" ]]; then
  SHARED="${SHARED:-/sdcard/opencode-shopify}"
  CONFIG="${CONFIG:-$HOME/.config/opencode}"
  PREFIX_BIN="${PREFIX_BIN:-$PREFIX/bin}"
elif [[ -d /sdcard/opencode-shopify ]]; then
  SHARED="${SHARED:-/sdcard/opencode-shopify}"
  CONFIG="${CONFIG:-$HOME/.config/opencode}"
else
  SHARED="${SHARED:-$HOME/.config/opencode/luxury-os-shared}"
  CONFIG="${CONFIG:-$HOME/.config/opencode}"
fi

DEST="$SHARED/luxury-os"
mkdir -p "$DEST" "$CONFIG/agent" "$CONFIG/command"
cp "$SRC/evidence-registry.json" "$SRC/luxury-os.py" "$SRC/README.md" "$DEST/"
cp "$SRC"/agents/*.md "$CONFIG/agent/"

# Create runner inside the shared folder (works both on phone storage and host)
cat > "$DEST/run-luxury-os.sh" <<EOF
#!/usr/bin/env bash
exec python3 "$DEST/luxury-os.py" "\$@"
EOF
chmod +x "$DEST/run-luxury-os.sh" "$DEST/luxury-os.py"

# Termux-native launcher -> invokes through proot Ubuntu (python3 + stdlib only)
if [[ -n "${TERMUX_VERSION:-}" && -n "$PREFIX_BIN" ]]; then
  cat > "$PREFIX_BIN/oc-luxury" <<EOF
#!/data/data/com.termux/files/usr/bin/env bash
exec proot-distro login --bind "$SHARED:/opt/shared" ubuntu -- \\
  python3 /opt/shared/luxury-os/luxury-os.py "\$@"
EOF
  chmod +x "$PREFIX_BIN/oc-luxury"
  echo "  launcher : oc-luxury"
fi

# Non-destructive orchestrator upgrade (idempotent via marker)
MARKER="<!-- LUXURY-CONVERSION-OS-UPGRADE -->"
ORCH="$CONFIG/agent/shopify-orchestrator.md"
if [[ -f "$ORCH" ]] && ! grep -qF "$MARKER" "$ORCH"; then
  cat >> "$ORCH" <<'EOF'

<!-- LUXURY-CONVERSION-OS-UPGRADE -->
## Luxury Conversion OS upgrade (evidence-gated creative stages)
After stage 1, run `python3 <shared>/luxury-os/luxury-os.py score --brief projects/<niche>/brief.json`
and delegate to:
- `@conversion-evidence-scientist` -> `evidence-verdict.md` (grade proof, reject simulated repos, pre-register A/B tests)
- `@luxury-art-director` -> `ART-DIRECTION.md` (bespoke material-derived signature, anti-template)
- `@interaction-gimmick-engineer` -> `INTERACTION-SPEC.md` (1 hero + 1 supporting gimmick, CWV/a11y budgets)
- `@landing-page-critic` -> `CRITIC-VERDICT.md` (score >= 85, zero COMPLIANCE/CWV flags; can BLOCK publishing)

Insert these between `luxury-ui-architect` (stage 4) and `luxury-frontend-builder` (stage 5),
and require `@landing-page-critic` PASS before stage 10 Shopify publishing.
Evidence source of truth: `<shared>/luxury-os/evidence-registry.json`.
Never confuse Awwwards craft recognition or open-source stars with measured conversion proof.
EOF
  echo "  upgraded : $ORCH"
fi

echo "=== Luxury Conversion OS installed ==="
echo "  shared   : $DEST"
echo "  agents   : $CONFIG/agent/{conversion-evidence-scientist,luxury-art-director,interaction-gimmick-engineer,landing-page-critic}.md"
echo "  verify   : python3 $DEST/luxury-os.py verify"
python3 "$DEST/luxury-os.py" verify
