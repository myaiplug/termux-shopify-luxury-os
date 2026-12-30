# Termux → OpenCode → 13-Agent Shopify Crew

**Main deliverable:** `termux-opencode-shopify-superstack.sh` (one file, ~50 KB, no external assets).
Send this single file to your friend (Telegram/USB/AirDrop), then on his phone:

```bash
bash termux-opencode-shopify-superstack.sh --all
```

## Before he runs it (important)
1. Install **Termux from F-Droid** — `https://f-droid.org/packages/com.termux/`
   The Google Play build is deprecated and broken on Android 12+ scoped storage.
2. Plug in the charger, connect to Wi-Fi, and leave **~10 GB free** on phone storage.
3. Allow the Android storage permission prompt when the script calls `termux-setup-storage`.

> Expect 20–45 minutes depending on phone speed and connection (Ubuntu rootfs, Node 22,
> OpenCode V2, Shopify CLI, llama.cpp build, and Hugging Face downloads). Re-running the
> script is safe: downloads resume and installed packages are skipped.

## What it installs
| Layer | What | Where |
|---|---|---|
| Termux base | `proot-distro`, `git`, `curl`, `jq`, `tmux`, `python`, `openssh`, `termux-api` | Termux `$PREFIX` |
| glibc Linux | Ubuntu rootfs + Node 22 + `@opencode/cli` (OpenCode V2) | proot Ubuntu |
| Phone storage | Hugging Face GGUF + ARM64 ONNX models, projects, docs, backups | `/sdcard/opencode-shopify/` |
| On-device LLM | `llama.cpp` built for ARM NEON + OpenAI-compatible server on `:8080` | `/opt/llama.cpp` |
| Shopify | `@shopify/cli` + `shopify_admin.py` (Admin GraphQL, dry-run by default) | `/opt/shared/bin` |
| Crew | 13 V2 agent files + `/shopify-launch` command + SOP + staged runner | `~/.config/opencode/` |

## Verified Hugging Face models (tier `standard`, ~1.7 GB)
- `Qwen/Qwen3-0.6B-GGUF` → `Qwen3-0.6B-Q8_0.gguf` (~0.6 GB) — offline triage/tagging
- `Qwen/Qwen2.5-1.5B-Instruct-GGUF` → `qwen2.5-1.5b-instruct-q4_k_m.gguf` (~1.0 GB) — offline drafts
- `sentence-transformers/all-MiniLM-L6-v2` → `onnx/model_qint8_arm64.onnx` (~25 MB) — semantic dedupe/clustering of research

Tiers: `--tier light` (~0.65 GB), `--tier standard` (default), `--tier full` (~2.7 GB + onnxruntime/transformers).
Re-run `bash termux-opencode-shopify-superstack.sh --models --tier light` to add/change models.

## First run after install
```bash
oc                       # launches OpenCode inside proot Ubuntu
/connect                 # connect a strong model (OpenCode Go / Claude / ChatGPT / Gemini / OpenRouter)
/models                  # select it for the heavy stages

# Store credentials (get Admin API token in Shopify Admin -> Settings -> Apps -> Develop apps)
echo 'export SHOPIFY_STORE_DOMAIN="your-store.myshopify.com"' >> ~/.bashrc
echo 'export SHOPIFY_ADMIN_ACCESS_TOKEN="shpat_..."' >> ~/.bashrc
source ~/.bashrc
shopify-admin whoami     # verify connection

oc-shopify /sdcard/opencode-shopify/projects/my-niche
/shopify-launch luxury espresso accessories, $40-$120, US market
```

## The 13-agent crew
1. `shopify-orchestrator` — coordinates, enforces hard gates
2. `market-demand-analyst` — sourced demand, competitors, buyer pain, GO/NO-GO
3. `unit-economics-modeler` — COGS, margin, break-even, max CAC, break-even ROAS
4. `niche-affiliate-scout` — verified complementary affiliate offers + FTC disclosure
5. `luxury-ui-architect` — Awwwards-grade visual system & section architecture
6. `luxury-frontend-builder` — React 18 + TS + Tailwind + Framer Motion storefront
7. `conversion-copywriter` — truthful benefit-led PDP copy & FAQ
8. `seo-review-author` — long-form review/buying guide for the "SEO doubling" goal
9. `metadata-tagging-engineer` — SEO tags, JSON-LD, metafields, tags, alt text, internal links
10. `compliance-proof-gate` — claim proof, FTC, ad policy, IP, schema; can BLOCK publishing
11. `shopify-integration-operator` — dry-run payloads, `--live` only after explicit approval
12. `agentic-marketing-director` — email/SMS flows, ad structure, creative briefs, budget caps (plans only)
13. `growth-analyst` — baselines, ShopifyQL queries, 30/60/90-day experiments

Staged automation: `shopify-pipeline projects/my-niche` halts on missing evidence or a compliance `BLOCKED` verdict.

## Honest limits (tell your friend)
- **Phones have no GPU acceleration for local LLMs.** A 1.5B Q4 GGUF runs ~3–8 tok/s — good for offline fallback, classification, and tagging drafts, *not* for Awwwards-grade frontend code or deep market research. Connect a strong model via `/connect` for the real pipeline; the downloaded phone models keep it working offline and cut API spend on routine tasks.
- **OpenCode V2's native binary is glibc**, which is why the script installs proot Ubuntu rather than running bare Termux.
- **"Proven successful" and "SEO doubling" are not guarantees.** The crew implements a proven *process*: cited research, margin math, compliance gates, structured metadata, and measured iteration. "SEO doubling" is defined as a measurable 2x organic-sessions goal with a 30-day baseline and 90-day window.
- **No auto-spam, no auto-ad-spend, no auto-publish.** Shopify mutations are dry-run until `--live` is explicitly passed; marketing sends and ad launches require human approval and opt-in.
- **FTC disclosure** is required wherever affiliate links appear.

## Useful flags
```bash
bash termux-opencode-shopify-superstack.sh --check                 # preflight only
bash termux-opencode-shopify-superstack.sh --opencode --agents     # skip models/llama/shopify
bash termux-opencode-shopify-superstack.sh --models --tier full    # add models later
bash termux-opencode-shopify-superstack.sh --uninstall             # clean removal
```
