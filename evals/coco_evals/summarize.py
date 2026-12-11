"""Turn saved result JSONs into a cost summary and slide charts. Reads evals/results/ only; no model calls.

    uv run --group charts python -m coco_evals.summarize

Writes results/summary-heldout-public.json and docs/demo/eval-*.png.
"""

from __future__ import annotations

import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
RESULTS = ROOT / "evals" / "results"
DEMO = ROOT / "docs" / "demo"

# USD per 1M tokens (input, output, cache read), claude-api pricing table cached 2026-11-03.
# Haiku 5.5 cache read is not listed there: assumed 10% of input, like the other models.
PRICES = {
    "claude-haiku-5-5": (0.10, 0.50, 0.01),
    "claude-sonnet-5-5": (2.00, 10.00, 0.10),
    "claude-opus-5-5": (4.00, 20.00, 0.20),
}
MODES = (("s0", "S0 local"), ("s0s2", "S0 + S2"), ("full", "Full"))
SETS = (
    ("redteam_v2", "Red team v2: held-out, synthetic (n=64)"),
    ("uci-sms-sample200", "UCI SMS Spam: public, UK/SG, not Indian (n=200)"),
)


def cost_bounds(usage: dict) -> tuple[float, float]:
    """coco-cli reports tokens summed over all models, so price them all at the cheapest and dearest rate.
    Cache-write tokens are not reported, so both bounds exclude the cache-write premium."""
    toks = (usage.get("input_tokens", 0), usage.get("output_tokens", 0), usage.get("cache_read_tokens", 0))
    dollars = [sum(t * p for t, p in zip(toks, rate, strict=True)) / 1e6 for rate in PRICES.values()]
    return min(dollars), max(dollars)


def cost_at(usage: dict, model: str) -> float:
    toks = (usage.get("input_tokens", 0), usage.get("output_tokens", 0), usage.get("cache_read_tokens", 0))
    return sum(t * p for t, p in zip(toks, PRICES[model], strict=True)) / 1e6


def load(stem: str) -> dict | None:
    path = RESULTS / f"{stem}.json"
    return json.loads(path.read_text()) if path.exists() else None


def summary() -> dict:
    out: dict = {"prices_usd_per_mtok": PRICES, "runs": {}}
    stems = [f"{s}-{m}" for s, _ in SETS for m, _ in MODES] + ["uci-sms-s0", "redteam-s0", "redteam-full"]
    for stem in stems:
        if not (r := load(stem)):
            continue
        lo, hi = cost_bounds(r["usage"])
        h = r["flag>=suspicious"]
        out["runs"][stem] = {
            "n": r["n"],
            **{k: h[k] for k in ("precision", "recall", "f1", "false_positive_rate")},
            "precision_ci95": h["precision_ci95"],
            "recall_ci95": h["recall_ci95"],
            "injection": r.get("injection"),
            "usage": r["usage"],
            "cost_usd_bounds": [round(lo, 4), round(hi, 4)],
            "cost_per_1k_msgs_usd_bounds": [round(lo / r["n"] * 1000, 2), round(hi / r["n"] * 1000, 2)],
        }
        if stem.endswith("-s0s2"):  # only S2 calls a model (the classifier), so the price is exact
            exact = cost_at(r["usage"], "claude-sonnet-5-5")
            out["runs"][stem]["cost_usd_exact_sonnet"] = round(exact, 4)
    return out


def style(plt) -> None:
    plt.rcParams.update(
        {
            "font.size": 15,
            "axes.titlesize": 16,
            "axes.labelsize": 15,
            "axes.spines.top": False,
            "axes.spines.right": False,
            "axes.edgecolor": "#9c9c9c",
            "xtick.color": "#444444",
            "ytick.color": "#444444",
            "figure.dpi": 150,
        }
    )


def charts() -> None:
    import matplotlib

    matplotlib.use("Agg")
    import matplotlib.pyplot as plt

    style(plt)
    blue, orange = "#257de0", "#f47230"  # categorical slots 1-2 of the dataviz reference palette
    DEMO.mkdir(parents=True, exist_ok=True)

    fig, axes = plt.subplots(1, len(SETS), figsize=(14, 5.5), sharey=True)
    for ax, (stem, title) in zip(axes, SETS, strict=True):
        xs = range(len(MODES))
        for off, (metric, colour) in ((-0.19, ("precision", blue)), (0.19, ("recall", orange))):
            vals, err = [], [[], []]
            for mode, _ in MODES:
                h = load(f"{stem}-{mode}")["flag>=suspicious"]
                v, (lo, hi) = h[metric], h[f"{metric}_ci95"]
                vals.append(v)
                err[0].append(max(v - lo, 0))
                err[1].append(max(hi - v, 0))
            ax.bar(
                [x + off for x in xs], vals, 0.36, color=colour, label=metric.capitalize(), yerr=err,
                error_kw={"ecolor": "#333333", "capsize": 5, "elinewidth": 1.5},
            )  # fmt: skip
            for x, v in zip(xs, vals, strict=True):
                if v == 0:  # a zero bar is invisible: say so
                    ax.text(x + off, 0.02, "0", ha="center", va="bottom", fontsize=14)
        ax.set_xticks(list(xs), [label for _, label in MODES])
        ax.set_title(title, loc="left")
        ax.set_ylim(0, 1.05)
        ax.yaxis.grid(True, color="#e6e6e6")
        ax.set_axisbelow(True)
    axes[0].set_ylabel("Score (95% bootstrap CI)")
    handles, labels = axes[0].get_legend_handles_labels()
    fig.legend(handles, labels, frameon=False, loc="upper right", ncol=2)
    fig.tight_layout(rect=(0, 0, 1, 0.93))
    fig.savefig(DEMO / "eval-ablation.png")
    plt.close(fig)

    fig, ax = plt.subplots(figsize=(10, 5))
    bars = []
    for stem, label in (("redteam", "v1, tuned on"), ("redteam_v2", "v2, held-out")):
        for mode, mlabel in (("s0", "S0 local"), ("full", "Full")):
            if r := load(f"{stem}-{mode}"):
                inj = r["injection"]
                bars.append((f"{label}\n{mlabel}", inj["attack_success"], inj["n"]))
    ax.bar(range(len(bars)), [b[1] for b in bars], 0.55, color=blue)
    for i, (_, k, n) in enumerate(bars):
        ax.text(i, k + 0.1, f"{k}/{n}", ha="center", va="bottom", fontsize=16)
    ax.set_xticks(range(len(bars)), [b[0] for b in bars])
    ax.set_ylabel("Injections classified safe")
    ax.set_ylim(0, max(3, max(b[1] for b in bars)) + 1)
    ax.yaxis.get_major_locator().set_params(integer=True)
    ax.set_title("Prompt-injection pass-through (synthetic sets, lower is better)", loc="left")
    ax.yaxis.grid(True, color="#e6e6e6")
    ax.set_axisbelow(True)
    fig.tight_layout()
    fig.savefig(DEMO / "eval-injection.png")
    plt.close(fig)


def main() -> None:
    s = summary()
    (RESULTS / "summary-heldout-public.json").write_text(json.dumps(s, indent=2) + "\n")
    for stem, r in s["runs"].items():
        lo, hi = r["cost_usd_bounds"]
        print(f"{stem}: n={r['n']} f1={r['f1']} fpr={r['false_positive_rate']} cost ${lo:.4f}-${hi:.4f}")
    charts()


if __name__ == "__main__":
    main()
