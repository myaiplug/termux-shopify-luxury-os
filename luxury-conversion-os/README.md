# Luxury Conversion OS

An evidence-scored, anti-template landing page system that upgrades the 13-agent
Shopify crew. It cross-joins three things that are usually kept separate:

| Input | What it actually proves | What it does NOT prove |
|---|---|---|
| Public A/B case studies + Google web.dev/CrUX field data | Measured conversion / speed outcomes in real contexts | That the same lift happens on your store |
| Awwwards luxury breakdowns (Cartier, CHANEL, Urban Jürgensen, Nymphai) | Award-level craft: material restraint, hidden gestures, cinematic chapters | Revenue or conversion lift |
| Open-source registries (shadcn/ui ~131k★ MIT, Magic UI ~24k★ MIT, React Bits ~54k★) | Maintainable, agent-installable primitives | Any conversion lift or visual originality |

**The improvement:** copying Magic UI / Aceternity blocks produces the templated
look you want to avoid; copying CRO case studies produces ugly generic pages;
copying Awwwards sites produces beautiful pages with no proof. This system scores
every pattern by evidence tier × luxury fit × anti-template strength, derives a
bespoke material signature from *your* product, enforces a Core Web Vitals and
accessibility budget, gates every gimmick behind a pre-registered test, and
auto-audits the finished page for clichés, fabricated proof, and dark patterns.

## What's inside
- `evidence-registry.json` — 30 cited sources, 20 scored patterns, 6 anti-patterns,
  14 cliché markers. Every pattern carries `evidence_tier`, measured outcome,
  context, guardrails, and implementation notes.
- `luxury-os.py` — stdlib-only Python 3 engine (works in Termux/proot/anywhere):
  - `verify` — validates every citation resolves and tier matches source type
  - `sample-brief` — prints a starter brief JSON
  - `score --brief brief.json` — ranks patterns for your specific niche/price/intent
  - `spec --brief brief.json --out DIR` — generates `DESIGN-SPEC.md`,
    `GIMMICK-SPEC.md`, `EXPERIMENT-PLAN.md`, `SELECTION.json`
  - `audit --path DIR` — anti-template, proof, FTC, accessibility & CWV audit (PASS / BLOCKED)
- `agents/` — 4 V2 OpenCode agents: `conversion-evidence-scientist`,
  `luxury-art-director`, `interaction-gimmick-engineer`, `landing-page-critic`
- `install-luxury-os.sh` — installs into the Termux stack and non-destructively
  upgrades `shopify-orchestrator.md`

## Honest evidence rules
- `A_B_TEST` > `FIELD_CORRELATION` > `AWARD_RECOGNITION` > `OPEN_SOURCE_ADOPTION`.
  Awwwards craft and GitHub stars never outrank measured conversion data.
- **Simulated GitHub "case studies" are explicitly rejected as market proof.**
  Several popular A/B repos label their traffic, conversions, or briefs as
  SIMULATED/FICTIONAL — fine for statistics code, useless as evidence.
- Lift numbers are **precedent with context**, never a promise for your store.
  Every selected pattern gets a pre-registered test: MDE, per-arm sample size,
  SRM check, Bonferroni correction, mobile speed guardrail, stop rule.
- Award-only craft devices (hidden gestures, opt-in Web Audio, scroll chapters)
  are shipped in a clearly labeled **Creative signature layer** behind an
  engagement/speed gate — never claimed as revenue drivers.

## Quick start (desktop or proot Ubuntu)
```bash
python3 luxury-os.py verify
python3 luxury-os.py sample-brief > brief.json
# edit brief.json for your niche
python3 luxury-os.py score --brief brief.json --top 12
python3 luxury-os.py spec --brief brief.json --out projects/my-niche/luxury-spec
python3 luxury-os.py audit --path projects/my-niche/storefront --out AUDIT-REPORT.md
```

## Install into the phone stack
```bash
bash install-luxury-os.sh
# or inside proot Ubuntu, against the Termux shared folder:
bash install-luxury-os.sh --shared /opt/shared \
  --config /root/.config/opencode
```
Inside Termux, `oc-luxury` runs the engine through proot Ubuntu. Inside OpenCode,
invoke `@conversion-evidence-scientist`, `@luxury-art-director`,
`@interaction-gimmick-engineer`, and `@landing-page-critic` — they are wired into
the orchestrator between stages 4 and 5, with a critic PASS required before any
Shopify `--live` publish.

## Evidence highlights (exact citations in the registry)
- Dedicated lander vs homepage: **+116% CVR** (17.1% vs 7.9%) — ConversionLab/BetterWorld
- High-intent CTA reframe: **+104% trial starts** — Unbounce/Going; **+137.5% CVR** — VWO/Kaya
- Guided quiz: **+144% CVR / +36% AOV** — Digioh/Lull; **+38% AOV** — ConvertFlow/Pease Doors
- 3D/AR configurator: **+30% CVR / +21% AOV** — Epigraph/Almost Heaven; **+100% PDP lift / 7x engaged** — Neighbor
- Speculation Rules prerender: **LCP -43%, CVR +101% mobile / +156% desktop** — web.dev/Ray-Ban
- CWV A/B: **+53.37% RPV / +33.13% CVR** — web.dev/Rakuten 24; Farfetch **-1.3% CVR per +100ms LCP**
- Speed guardrail that killed a gimmick: autoplay demo variant failed <=2,400ms mobile gate while interactive finder won **+53.7%** — Internee.pk A/B/n
