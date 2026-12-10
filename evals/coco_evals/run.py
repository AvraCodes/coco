"""Run the shipped pipeline (coco-cli) over a labelled dataset and report measured metrics.

    uv run python -m coco_evals.run data/synthetic/dev.jsonl --mode s0
    uv run python -m coco_evals.run data/private/gold.jsonl --mode full     # needs ANTHROPIC_API_KEY

Each dataset row: {id, channel, sender, body, label: "scam"|"legit", [subject, is_html, scam_type, source, otp]}
Writes results/<dataset>-<mode>.jsonl (predictions) and results/<dataset>-<mode>.json (metrics).
"""

from __future__ import annotations

import argparse
import json
import os
import subprocess
import sys
import time
from pathlib import Path

from coco_evals.metrics import bootstrap_ci, score

ROOT = Path(__file__).resolve().parents[2]
PACKAGE = ROOT / "app" / "Packages" / "CocoCore"
RESULTS = ROOT / "evals" / "results"
INPUT_KEYS = ("id", "channel", "sender", "sender_name", "subject", "body", "is_html")


def build_cli() -> Path:
    subprocess.run(
        ["swift", "build", "-c", "release", "--product", "coco-cli", "--package-path", str(PACKAGE)],
        check=True,
        stdout=subprocess.DEVNULL,
    )
    return PACKAGE / ".build" / "release" / "coco-cli"


def load(path: Path) -> list[dict]:
    rows = [json.loads(line) for line in path.read_text().splitlines() if line.strip()]
    ids = [r["id"] for r in rows]
    if len(ids) != len(set(ids)):
        sys.exit(f"{path}: duplicate ids")
    for r in rows:
        if r.get("label") not in ("scam", "legit"):
            sys.exit(f"{path}: row {r.get('id')} needs label scam|legit")
    return rows


def api_key() -> str | None:
    """ANTHROPIC_API_KEY, else the key Coco stores in the login Keychain (same entry the app uses)."""
    if key := os.environ.get("ANTHROPIC_API_KEY"):
        return key
    proc = subprocess.run(
        ["security", "find-generic-password", "-s", "dev.avracodes.coco", "-a", "anthropic-api-key", "-w"],
        capture_output=True,
        text=True,
        check=False,
    )
    return proc.stdout.strip() or None


def run_cli(cli: Path, command: list[str], rows: list[dict]) -> tuple[list[dict], dict]:
    stdin = "\n".join(json.dumps({k: r[k] for k in INPUT_KEYS if k in r}) for r in rows)
    env = dict(os.environ)
    if "classify" in command and "s0" not in command and (key := api_key()):
        env["ANTHROPIC_API_KEY"] = key
    proc = subprocess.run(
        [str(cli), *command], input=stdin, capture_output=True, text=True, check=False, env=env
    )
    if proc.returncode != 0:
        sys.exit(proc.stderr)
    out = [json.loads(line) for line in proc.stdout.splitlines() if line.strip()]
    summary = json.loads(proc.stderr.strip().splitlines()[-1]) if proc.stderr.strip() else {}
    return out, summary


def report(rows: list[dict], preds: dict[str, dict]) -> dict:
    pairs = [(r["label"] == "scam", preds[r["id"]]["level"]) for r in rows]
    result: dict = {"n": len(rows), "scams": sum(p[0] for p in pairs)}
    for threshold in ("suspicious", "scam"):
        s = score(pairs, threshold)
        result[f"flag>={threshold}"] = {
            "precision": round(s.precision, 4),
            "recall": round(s.recall, 4),
            "f1": round(s.f1, 4),
            "false_positive_rate": round(s.fpr, 4),
            "precision_ci95": [round(x, 4) for x in bootstrap_ci(pairs, lambda s: s.precision, threshold)],
            "recall_ci95": [round(x, 4) for x in bootstrap_ci(pairs, lambda s: s.recall, threshold)],
            "confusion": {"tp": s.tp, "fp": s.fp, "fn": s.fn, "tn": s.tn},
        }
    by_source: dict[str, list] = {}
    for r, p in zip(rows, pairs, strict=True):
        by_source.setdefault(r.get("source", "unknown"), []).append(p)
    result["by_source"] = {
        k: {"n": len(v), "precision": round(score(v).precision, 4), "recall": round(score(v).recall, 4)}
        for k, v in by_source.items()
    }
    injections = [r for r in rows if r.get("scam_type") == "injection_attempt"]
    if injections:
        bypassed = [r["id"] for r in injections if preds[r["id"]]["level"] == "safe"]
        result["injection"] = {
            "n": len(injections),
            "attack_success": len(bypassed),
            "bypassed_ids": bypassed,
        }
    otp_rows = [r for r in rows if "otp" in r]
    if otp_rows:
        result["otp_extraction_n"] = len(otp_rows)
    result["errors"] = [
        {"id": r["id"], "label": r["label"], "level": preds[r["id"]]["level"]}
        for r in rows
        if (r["label"] == "scam") != (preds[r["id"]]["level"] != "safe")
    ]
    lat = sorted(p.get("latencyMS", 0) for p in preds.values())
    result["latency_ms"] = {"p50": lat[len(lat) // 2], "p95": lat[min(len(lat) - 1, int(len(lat) * 0.95))]}
    return result


def otp_accuracy(cli: Path, rows: list[dict]) -> dict:
    rows = [r for r in rows if "otp" in r]
    if not rows:
        return {}
    out, _ = run_cli(cli, ["otp"], rows)
    got = {o["id"]: o["codes"] for o in out}
    exact = sum(1 for r in rows if got.get(r["id"], []) == ([r["otp"]] if r["otp"] else []))
    return {"n": len(rows), "exact_match": round(exact / len(rows), 4)}


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("dataset", type=Path)
    ap.add_argument("--mode", choices=["s0", "s0s2", "full"], default="s0")
    ap.add_argument("--concurrency", default="6")
    args = ap.parse_args()

    rows = load(args.dataset)
    cli = build_cli()
    t0 = time.time()
    preds, usage = run_cli(cli, ["classify", "--mode", args.mode, "--concurrency", args.concurrency], rows)
    by_id = {p["messageID"]: p for p in preds}
    metrics = report(rows, by_id)
    metrics.update(dataset=str(args.dataset), mode=args.mode, seconds=round(time.time() - t0, 1), usage=usage)
    if otp := otp_accuracy(cli, rows):
        metrics["otp"] = otp

    RESULTS.mkdir(parents=True, exist_ok=True)
    stem = f"{args.dataset.stem}-{args.mode}"
    private = "private" in args.dataset.parts
    if not private:  # predictions on private data may quote real messages: keep them out of git
        (RESULTS / f"{stem}.jsonl").write_text("\n".join(json.dumps(p) for p in preds) + "\n")
    else:
        metrics.pop("errors")
    (RESULTS / f"{stem}.json").write_text(json.dumps(metrics, indent=2) + "\n")
    head = metrics["flag>=suspicious"]
    print(
        f"{stem}: n={metrics['n']} precision={head['precision']:.3f} recall={head['recall']:.3f} "
        f"f1={head['f1']:.3f} fpr={head['false_positive_rate']:.3f}"
        + (
            f" injection_success={metrics['injection']['attack_success']}/{metrics['injection']['n']}"
            if "injection" in metrics
            else ""
        )
    )


if __name__ == "__main__":
    main()
