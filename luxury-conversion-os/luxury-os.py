#!/usr/bin/env python3
"""Luxury Conversion OS — evidence-scored, anti-template landing page system.

Stdlib-only Python 3. Works in Termux/proot Ubuntu, macOS, Linux, Windows.

Commands:
  verify                          Validate evidence registry integrity
  sample-brief                    Print a starter brief JSON
  score  --brief brief.json       Rank proven patterns for a specific offer
  spec   --brief brief.json --out DIR   Generate bespoke design/gimmick/experiment specs
  audit  --path DIR               Anti-template, proof, compliance & CWV audit
"""
import argparse, json, math, os, re, sys, textwrap
from datetime import date
from urllib.parse import urlparse

HERE = os.path.dirname(os.path.abspath(__file__))
REGISTRY = os.path.join(HERE, "evidence-registry.json")

EVIDENCE_WEIGHT = {
    "A_B_TEST": 1.00,
    "FIELD_CORRELATION": 0.82,
    "METHOD": 0.70,
    "AWARD_RECOGNITION": 0.62,
    "HEURISTIC": 0.45,
    "OPEN_SOURCE_ADOPTION": 0.35,
}
RISK_PENALTY = {"low": 0.0, "medium": 0.06, "high": 0.14}
CWV_PENALTY = {"positive": -0.03, "none": 0.0, "low": 0.02, "medium": 0.05, "high": 0.10}

DEFAULT_BRIEF = {
    "niche": "hand-finished espresso accessories",
    "product_type": "configurable_products",
    "price_band": "luxury",
    "price_range_usd": [120, 450],
    "traffic_source": "paid_search",
    "primary_intent": "transactional",
    "device_mix": {"mobile": 0.72, "desktop": 0.28},
    "brand_voice": "quiet, authoritative, material-led",
    "material": "brushed brass, walnut, stone",
    "craft_proof": ["hand-finished in small batches", "lifetime service"],
    "audience": "design-conscious home baristas",
    "offer": "hero product + engraving + care kit",
    "gimmick_budget": 2,
    "monthly_sessions": 25000,
    "current_cvr": 0.021,
    "affiliate_links": False,
}


def load_registry():
    with open(REGISTRY, encoding="utf-8") as f:
        return json.load(f)


def cmd_verify(_args):
    reg = load_registry()
    srcs = {s["id"]: s for s in reg["sources"]}
    pats = {p["id"]: p for p in reg["patterns"]}
    errors = []
    for sid, s in srcs.items():
        u = urlparse(s["url"])
        if u.scheme not in ("http", "https") or not u.netloc:
            errors.append(f"source {sid}: invalid URL {s['url']}")
        if s["type"] not in ("A_B_TEST", "FIELD_CORRELATION", "AWARD_RECOGNITION", "OPEN_SOURCE_ADOPTION"):
            errors.append(f"source {sid}: unknown type {s['type']}")
    for p in reg["patterns"]:
        for sid in p["sources"]:
            if sid not in srcs:
                errors.append(f"pattern {p['id']}: missing source {sid}")
        if p["evidence_tier"] not in EVIDENCE_WEIGHT:
            errors.append(f"pattern {p['id']}: unknown tier {p['evidence_tier']}")
        src_tiers = {srcs[s]["type"] for s in p["sources"] if s in srcs}
        if src_tiers and p["evidence_tier"] not in src_tiers:
            errors.append(f"pattern {p['id']}: tier {p['evidence_tier']} not in source types {src_tiers}")
        for k in ("luxury_fit", "anti_template", "effort"):
            if not 1 <= p[k] <= 5:
                errors.append(f"pattern {p['id']}: {k} out of range")
    ab = [p for p in reg["patterns"] if p["evidence_tier"] == "A_B_TEST"]
    award = [p for p in reg["patterns"] if p["evidence_tier"] == "AWARD_RECOGNITION"]
    print(f"Registry v{reg['schema_version']} ({reg['compiled']})")
    print(f"  sources      : {len(srcs)}")
    print(f"  patterns     : {len(pats)}  (A/B tested: {len(ab)}, award-recognized: {len(award)})")
    print(f"  anti-patterns: {len(reg['anti_patterns'])}")
    print(f"  clichés      : {len(reg['anti_template_cliches'])}")
    if errors:
        print("\nERRORS:")
        for e in errors:
            print("  -", e)
        sys.exit(1)
    print("\nPASS: all citations resolve and tiers match source types.")


def cmd_sample_brief(_args):
    print(json.dumps(DEFAULT_BRIEF, indent=2))


def relevance(brief, p):
    tags = {brief.get("product_type"), brief.get("traffic_source"), brief.get("primary_intent")}
    applies = set(p["applies_to"])
    hits = len((tags & applies) - {None})
    score = 0.35 + min(hits, 2) * 0.22
    if "all" in applies:
        score = max(score, 0.78)
    if p["price_bands"] and brief.get("price_band") not in p["price_bands"] and "all" not in p["price_bands"]:
        score -= 0.20
    if brief.get("primary_intent") not in p["intent"] and "all" not in p["intent"]:
        score -= 0.12
    # Luxury briefs should not be dragged down by mid-market-only performance hacks
    if brief.get("price_band") == "luxury" and p["category"] in ("performance", "method"):
        score = max(score, 0.85)
    return max(0.0, min(1.0, score))


def score_patterns(brief, reg):
    ranked = []
    for p in reg["patterns"]:
        ev = EVIDENCE_WEIGHT[p["evidence_tier"]]
        lux = p["luxury_fit"] / 5.0
        anti = p["anti_template"] / 5.0
        rel = relevance(brief, p)
        raw = ev * 0.42 + lux * 0.20 + anti * 0.23 + rel * 0.15
        penalty = ((p["effort"] - 1) / 4.0) * 0.12 + RISK_PENALTY[p["risk"]] + CWV_PENALTY[p["cwv_impact"]]
        final = max(0.0, min(1.0, raw - penalty))
        ranked.append({**p, "score": round(final, 4),
                       "components": {"evidence": round(ev, 3), "luxury": round(lux, 3),
                                      "anti_template": round(anti, 3), "relevance": round(rel, 3),
                                      "penalty": round(penalty, 3)}})
    ranked.sort(key=lambda x: -x["score"])
    return ranked


def cmd_score(args):
    with open(args.brief, encoding="utf-8") as f:
        brief = json.load(f)
    reg = load_registry()
    ranked = score_patterns(brief, reg)
    print(f"RANKED PATTERNS for '{brief.get('niche')}' "
          f"({brief.get('price_band')}, {brief.get('primary_intent')})")
    print(f"{'#':>2}  {'ID':<5} {'Score':>6} {'Tier':<22} {'G?:':<3} Name")
    for i, p in enumerate(ranked[:args.top], 1):
        print(f"{i:>2}  {p['id']:<5} {p['score']:>6.3f} {p['evidence_tier']:<22} "
              f"{'Y' if p['gimmick'] else '-':<3} {p['name']}")
    if args.json:
        print("\n" + json.dumps(ranked[:args.top], indent=2))


def sample_size(base_rate, mde_rel=0.20, alpha=0.05, power=0.80):
    """Two-proportion normal approximation, per arm."""
    p1 = max(0.001, min(0.999, base_rate))
    p2 = max(0.001, min(0.999, p1 * (1 + mde_rel)))
    z_a, z_b = 1.95996, 0.84162
    pbar = (p1 + p2) / 2.0
    num = (z_a * math.sqrt(2 * pbar * (1 - pbar)) + z_b * math.sqrt(p1 * (1 - p1) + p2 * (1 - p2))) ** 2
    den = (p2 - p1) ** 2
    return int(math.ceil(num / den))


def palette_from_material(material):
    """Derive a restrained two-color + accent system from the product's material words."""
    m = (material or "").lower()
    if any(w in m for w in ("brass", "gold", "bronze", "copper")):
        return {"ink": "#141311", "paper": "#F5F1E8", "accent": "#9A7B4F", "muted": "#6E675C"}
    if any(w in m for w in ("walnut", "wood", "oak", "leather", "stone", "marble")):
        return {"ink": "#1A1714", "paper": "#F4F0E9", "accent": "#8A6B4E", "muted": "#6B645C"}
    if any(w in m for w in ("silver", "steel", "titanium", "glass", "ceramic")):
        return {"ink": "#0B0E12", "paper": "#F6F7F5", "accent": "#7E8B94", "muted": "#5D666E"}
    if any(w in m for w in ("linen", "silk", "cashmere", "cotton")):
        return {"ink": "#1D1B19", "paper": "#F7F4EE", "accent": "#B9A994", "muted": "#6F6A62"}
    return {"ink": "#121212", "paper": "#F6F4EF", "accent": "#8C7A63", "muted": "#68645E"}


def signature_name(brief):
    m = (brief.get("material") or brief.get("niche") or "craft").split(",")[0].strip()
    return f"The {m.title()} Ritual"


def cmd_spec(args):
    with open(args.brief, encoding="utf-8") as f:
        brief = json.load(f)
    reg = load_registry()
    src_map = {s["id"]: s for s in reg["sources"]}
    ranked = score_patterns(brief, reg)
    gimmick_budget = int(brief.get("gimmick_budget", 2))
    selected, gimmicks = [], 0
    for p in ranked:
        if p["gimmick"]:
            if gimmicks >= gimmick_budget:
                continue
            gimmicks += 1
        selected.append(p)
        if len(selected) >= args.limit:
            break

    out = args.out
    os.makedirs(out, exist_ok=True)
    pal = palette_from_material(brief.get("material"))
    sig = signature_name(brief)
    base_cvr = float(brief.get("current_cvr", 0.02))
    n_per_arm = sample_size(base_cvr)

    def cites(p):
        return ", ".join(f"[{sid}]({src_map[sid]['url']})" for sid in p["sources"] if sid in src_map)

    # 1. DESIGN-SPEC.md
    lines = [f"# {sig} — Bespoke Luxury Landing Spec", "",
             f"Generated {date.today().isoformat()} | Brief: `{brief.get('niche')}` | "
             f"Voice: {brief.get('brand_voice')}", "",
             "## Anti-template signature (non-negotiable)",
             f"- **Signature device:** {sig} — one material-led interaction tied to the product's real craft.",
             "- **Forbidden stack:** purple-blue gradient mesh, glowing border cards, 3 equal feature cards,",
             "  floating dashboard mockups, invented social-proof counters, autoplay hero video, stock lifestyle photos.",
             f"- **Palette (derived from '{brief.get('material')}'):** ink `{pal['ink']}`, paper `{pal['paper']}`,",
             f"  accent `{pal['accent']}`, muted `{pal['muted']}`. Two base colors only; accent < 8% of surface.",
             "- **Typography:** one high-contrast editorial serif for display + one quiet grotesk for body;",
             "  display 56-96px desktop / 36-48px mobile, body 16-18px with 1.6 line-height.",
             "- **Grid/spacing:** 12-column editorial grid, 8pt spacing scale, >= 120px section rhythm on desktop.",
             "- **Motion:** Framer Motion only (no CSS transitions), 0.5-0.9s custom ease [0.22, 1, 0.36, 1],",
             "  scroll reveals staggered by 80ms, full `prefers-reduced-motion` fallback.", "",
             "## Performance budget (evidence-backed)",
             "- LCP < 2.0s target / 2.5s hard ceiling; INP < 200ms; CLS < 0.1.",
             "- Server-render headline + hero + CTA; explicit width/height on all media; `fetchpriority=high` on LCP.",
             "- Speculation Rules prerender for PDP/next step; lazy-load any 3D canvas behind a poster frame.",
             "- No third-party pixels without a measured conversion justification.",
             f"- Mobile share {int(float(brief.get('device_mix', {}).get('mobile', 0.7))*100)}% => mobile is the primary design target.", "",
             "## Section choreography (ranked evidence patterns)", ""]
    for i, p in enumerate(selected, 1):
        lines += [f"### {i}. {p['name']}  —  score {p['score']:.3f} · {p['evidence_tier']}",
                  f"- **Evidence:** {p['measured_outcome']} ({cites(p)})",
                  f"- **Context:** {p['context']}",
                  f"- **Implementation:** {p['implementation']}",
                  f"- **Guardrails:** {'; '.join(p['guardrails'])}", ""]
    lines += ["## Copy & proof rules",
              f"- Voice: {brief.get('brand_voice')}. Offer: {brief.get('offer')}.",
              f"- Craft proof to substantiate visually: {', '.join(brief.get('craft_proof', [])) or 'none supplied'}.",
              "- Every quantitative/performance claim needs a citation or it is removed.",
              "- Affiliate links require a clear, conspicuous FTC disclosure before the link.",
              "- No aggregateRating/review JSON-LD without real, verifiable reviews.", ""]
    with open(os.path.join(out, "DESIGN-SPEC.md"), "w", encoding="utf-8") as f:
        f.write("\n".join(lines))

    # 2. GIMMICK-SPEC.md
    gs = [f"# Signature Interaction / Gimmick Spec — {sig}", "",
          "Rule: at most one hero interaction + one supporting interaction. Everything else is quiet.",
          "No interaction may hide price, shipping, returns, or the primary CTA.", ""]
    gimmicks_sel = [p for p in selected if p["gimmick"]]
    for i, p in enumerate(gimmicks_sel, 1):
        gs += [f"## {i}. {p['name']} ({p['evidence_tier']})",
               f"- **Evidence:** {p['measured_outcome']} — {cites(p)}",
               f"- **Honest caveat:** {'Award recognition is aesthetic proof, not revenue proof.' if p['evidence_tier'] == 'AWARD_RECOGNITION' else 'Lift was measured in another context; validate on your own traffic.'}",
               f"- **Build:** {p['implementation']}",
               f"- **Guardrails:** {'; '.join(p['guardrails'])}",
               f"- **Effort {p['effort']}/5 · risk {p['risk']} · CWV impact {p['cwv_impact']}**", ""]
    if not gimmicks_sel:
        gs.append("No evidence-ranked gimmicks selected for this brief.")

    # Always add an explicit, clearly-labeled creative craft layer for luxury briefs.
    craft = [p for p in ranked if p["evidence_tier"] == "AWARD_RECOGNITION" and p["gimmick"]]
    craft.sort(key=lambda p: -(p["anti_template"] * p["luxury_fit"] / (1 + p["effort"] * 0.25)))
    gs += ["", "## Creative signature layer (Awwwards craft — aesthetic proof only)",
           "These are NOT conversion-proven. Ship them only as an enhancement behind a",
           "speed/engagement gate, never in place of the evidence-ranked patterns above.", ""]
    for p in craft[:2]:
        gs += [f"- **{p['name']}** [{p['id']}]: {p['implementation']}",
               f"  - Award evidence: {p['measured_outcome']} ({cites(p)})",
               f"  - Guardrails: {'; '.join(p['guardrails'])}", ""]

    gs += ["## Universal interaction guardrails",
           "- Muted by default for sound; explicit opt-in toggle only.",
           "- Keyboard parity + focus-visible on every gesture; `prefers-reduced-motion` disables choreography.",
           "- Poster frame + click/tap to activate for WebGL/3D/AR; never block LCP.",
           "- Track interaction start / completion / add-to-cart as GA4 events for the experiment readout.", ""]
    with open(os.path.join(out, "GIMMICK-SPEC.md"), "w", encoding="utf-8") as f:
        f.write("\n".join(gs))

    # 3. EXPERIMENT-PLAN.md
    ep = ["# Pre-Registered Experiment Plan", "",
          f"Baseline CVR: {base_cvr:.2%} | Monthly sessions: {brief.get('monthly_sessions', 'unknown')}",
          f"Approx sample per arm for 20% relative MDE at 80% power / alpha 0.05: **{n_per_arm:,} sessions**",
          (f"Estimated runtime at current traffic: **~{2*n_per_arm/max(1,int(brief.get('monthly_sessions', 1)))*30:.0f} days**"
           if brief.get("monthly_sessions") else "Traffic not supplied; calculate runtime before launch."), "",
          "## Validity gates (no wins without all four)",
          "1. Pre-registered primary metric, MDE, and sample size before launch.",
          "2. Sample Ratio Mismatch check (chi-square p > 0.01).",
          "3. Mobile speed guardrail: LCP <= 2.5s, INP <= 200ms, CLS <= 0.1 on the variant.",
          "4. Minimum sample reached + Bonferroni correction for >1 variant; report 95% confidence interval.", "",
          "## Experiments (highest score first)", ""]
    for i, p in enumerate(selected[:6], 1):
        ep += [f"### E{i}: {p['name']} [{p['id']}]",
               f"- **Hypothesis:** Applying '{p['name']}' to '{brief.get('niche')}' will improve the primary conversion metric without breaching speed guardrails.",
               f"- **Why:** {p['measured_outcome']} ({cites(p)})",
               f"- **Primary metric:** {p['metric']} | **Guardrails:** mobile LCP, INP, refund rate, AOV",
               f"- **Stop rule:** stop at {n_per_arm:,}/arm or if mobile LCP > 2.5s for 48h.",
               f"- **Risk:** {p['risk']} | **Effort:** {p['effort']}/5", ""]
    ep += ["## Source ledger", ""]
    for sid in sorted({s for p in selected for s in p["sources"]}):
        s = src_map.get(sid)
        if s:
            ep.append(f"- [{sid}] {s['title']} ({s['date']}) — {s['url']}")
    with open(os.path.join(out, "EXPERIMENT-PLAN.md"), "w", encoding="utf-8") as f:
        f.write("\n".join(ep))

    with open(os.path.join(out, "SELECTION.json"), "w", encoding="utf-8") as f:
        json.dump({"brief": brief, "signature": sig, "palette": pal,
                   "selected": selected, "full_ranking": ranked}, f, indent=2)
    print(f"Generated in {out}: DESIGN-SPEC.md, GIMMICK-SPEC.md, EXPERIMENT-PLAN.md, SELECTION.json")
    print(f"Selected {len(selected)} patterns, {len(gimmicks_sel)} gimmicks | signature: {sig}")


CLICHE_PATTERNS = [
    (r"purple[- ]?blue|gradient[- ]?mesh|aurora[- ]?background", "Generic gradient-mesh hero"),
    (r"glowing (border|card|button)|border[- ]?beam", "Generic glowing-border effect"),
    (r"trusted by\s+[\d,]+\+?", "Unverified social-proof counter"),
    (r"\b\d{2,}% off\b.*\btoday only\b|only\s+\d+\s+left in stock", "Unsubstantiated scarcity/urgency"),
    (r"revolutioniz(e|ing) your (workflow|business)", "Generic AI/SaaS headline"),
    (r"10,000\+ (customers|users|brands)", "Fabricated-scale claim"),
    (r"cookie[- ]?cutter bento|bento grid with icons", "Template bento grid"),
]
PROOF_PATTERNS = [
    (r"(\+?\d{2,4}%\s*(conversion|lift|roas|aov))", "Quantitative lift claim — needs a dated source"),
    (r"(\d[\d,.]*\s*(stars?|reviews?))", "Review claim — needs real review data and schema parity"),
]
CWV_PATTERNS = [
    (r"<video[^>]*\bautoplay\b", "Autoplay video (mobile LCP/INP risk)"),
    (r"<img(?![^>]*\bwidth=)", "Image without explicit width/height (CLS risk)"),
    (r"detectlighthouse|lighthouse[- ]?trick|fake[- ]?lcp", "CWV manipulation script — hard block"),
]


def cmd_audit(args):
    reg = load_registry()
    cliches = set(c.lower() for c in reg["anti_template_cliches"])
    files = []
    if os.path.isfile(args.path):
        files = [args.path]
    else:
        for root, dirs, fs in os.walk(args.path):
            dirs[:] = [d for d in dirs if d not in ("node_modules", ".git", "dist", ".next")]
            for fn in fs:
                if fn.lower().endswith((".html", ".tsx", ".jsx", ".css", ".md", ".json")):
                    files.append(os.path.join(root, fn))
    findings = []
    total_words = 0
    for fp in files:
        try:
            with open(fp, encoding="utf-8", errors="ignore") as f:
                text = f.read()
        except OSError:
            continue
        total_words += len(text.split())
        low = text.lower()
        for c in cliches:
            if c in low:
                findings.append(("cliche", fp, f"Cliché marker: '{c}'"))
        for pat, label in CLICHE_PATTERNS:
            for m in re.finditer(pat, text, re.I):
                findings.append(("cliche", fp, f"{label}: '{m.group(0)[:80]}'"))
        for pat, label in PROOF_PATTERNS:
            for m in re.finditer(pat, text, re.I):
                findings.append(("proof", fp, f"{label}: '{m.group(0)[:80]}'"))
        for pat, label in CWV_PATTERNS:
            for m in re.finditer(pat, text, re.I | re.S):
                findings.append(("cwv", fp, f"{label}: '{m.group(0)[:80]}'"))
        if "affiliate" in low and "disclosure" not in low and "commission" not in low:
            findings.append(("compliance", fp, "Affiliate mention without disclosure language"))
        if ("aggregateRating" in text or '"review":' in text) and not any(
            "verified" in x.lower() for x in files
        ):
            findings.append(("compliance", fp, "Review/rating structured data with no visible proof file"))
        if ("framer-motion" in low or "gsap" in low or "ScrollTrigger" in text) and "reduced-motion" not in low:
            findings.append(("a11y", fp, "Motion library used without prefers-reduced-motion handling"))
        if re.search(r"<script[^>]*src=", text, re.I) and len(re.findall(r"<script[^>]*src=", text, re.I)) > 8:
            findings.append(("cwv", fp, "More than 8 external scripts — INP/LCP risk"))

    weights = {"cliche": 8, "proof": 10, "cwv": 12, "compliance": 15, "a11y": 6}
    deductions = sum(weights.get(k, 5) for k, _, _ in findings)
    score = max(0, 100 - deductions)
    verdict = "PASS" if score >= 85 and not any(k in ("compliance", "cwv") for k, _, _ in findings) else "BLOCKED"

    report = [f"# Luxury OS Anti-Template & Evidence Audit", "",
              f"Path: `{args.path}` | Files scanned: {len(files)} | Words: {total_words:,}",
              f"**Score: {score}/100 — {verdict}**", "",
              "| Severity | File | Finding |", "|---|---|---|"]
    for k, fp, msg in sorted(findings, key=lambda x: list(weights).index(x[0])):
        report.append(f"| {k.upper()} | `{os.path.relpath(fp, args.path) if os.path.isdir(args.path) else fp}` | {msg} |")
    if not findings:
        report.append("| — | — | No cliché, proof, compliance, accessibility, or CWV flags. |")
    report += ["", "## Fixes (highest weight first)",
               "1. Remove every cliché marker and replace with a material/craft-specific detail.",
               "2. Source or delete every unsubstantiated number; add dated citations to the evidence ledger.",
               "3. Fix CWV blockers (autoplay, unsized media, excess scripts) before adding more motion.",
               "4. Add visible FTC disclosure wherever affiliate links appear; remove review schema without real reviews.",
               "5. Add `prefers-reduced-motion` and keyboard parity to every gesture.", ""]
    text = "\n".join(report)
    if args.out:
        with open(args.out, "w", encoding="utf-8") as f:
            f.write(text)
    print(text)
    if verdict == "BLOCKED":
        sys.exit(2)


def main():
    p = argparse.ArgumentParser(description="Luxury Conversion OS — evidence-scored, anti-template landing pages")
    sub = p.add_subparsers(dest="cmd", required=True)
    sub.add_parser("verify")
    sub.add_parser("sample-brief")
    s = sub.add_parser("score")
    s.add_argument("--brief", required=True)
    s.add_argument("--top", type=int, default=12)
    s.add_argument("--json", action="store_true")
    g = sub.add_parser("spec")
    g.add_argument("--brief", required=True)
    g.add_argument("--out", required=True)
    g.add_argument("--limit", type=int, default=10)
    a = sub.add_parser("audit")
    a.add_argument("--path", required=True)
    a.add_argument("--out", default=None)
    args = p.parse_args()
    {"verify": cmd_verify, "sample-brief": cmd_sample_brief,
     "score": cmd_score, "spec": cmd_spec, "audit": cmd_audit}[args.cmd](args)


if __name__ == "__main__":
    main()
