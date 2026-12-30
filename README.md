# Termux OpenCode Shopify + Luxury Conversion OS

Two systems in one repo, designed for Android/Termux but runnable on any POSIX box:

1. **[`termux-opencode-shopify-superstack.sh`](termux-opencode-shopify-superstack.sh)** — one-file Termux bootstrap for OpenCode V2 (via glibc proot Ubuntu), Hugging Face models on phone storage, optional on-device llama.cpp, Shopify CLI + Admin GraphQL operator, and a **13-agent Shopify commerce crew** (research → unit economics → affiliate offers → luxury design → frontend → copy → SEO review → metadata → compliance gate → Shopify publishing → marketing → growth). Full guide: [`TERMUX-SHOPIFY-STACK-README.md`](TERMUX-SHOPIFY-STACK-README.md).
2. **[`luxury-conversion-os/`](luxury-conversion-os/)** — evidence-scored, anti-template landing page system: 30 cited sources, 20 graded patterns, a stdlib Python scoring/spec/audit engine, and 4 additional OpenCode agents wired into the orchestrator. Full guide: [`luxury-conversion-os/README.md`](luxury-conversion-os/README.md).

> Related repo: **[`myaiplug/termux-local-ai-mega`](https://github.com/myaiplug/termux-local-ai-mega)** — native Termux on-device AI stack (Vulkan/KleidiAI llama.cpp, Whisper, Ollama, Python AI libs). Use that for bare-Termux native inference; use this repo for the OpenCode V2 + Shopify agent pipeline and luxury landing-page intelligence.

## One-command setup (Android / Termux from F-Droid)

```bash
bash termux-opencode-shopify-superstack.sh --all
# then upgrade with the evidence-scored luxury system:
cd luxury-conversion-os && bash install-luxury-os.sh
```

Then inside OpenCode: `/connect` a strong model for research/design/code stages, and run `/shopify-launch <niche>`.

## Local engine quick start (no API keys required)

```bash
cd luxury-conversion-os
python3 luxury-os.py verify
python3 luxury-os.py sample-brief > brief.json
python3 luxury-os.py score --brief brief.json
python3 luxury-os.py spec --brief brief.json --out projects/my-niche/luxury-spec
python3 luxury-os.py audit --path projects/my-niche/storefront
```

## Safety & honesty
- On-phone GGUF models are offline fallback/triage (~3–8 tok/s); heavy stages need a connected model via `/connect`.
- Awwwards craft recognition and open-source star counts are **never** presented as conversion proof. Simulated GitHub A/B repos are explicitly rejected as evidence.
- Shopify writes are dry-run until `--live`; no auto-ad-spend, no unsolicited messaging, no fabricated reviews or scarcity.

License: MIT.
