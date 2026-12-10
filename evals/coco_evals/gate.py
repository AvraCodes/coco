"""CI regression gate: local (S0) checks on the committed synthetic sets must not get worse.

Runs without an API key. Fails if precision/recall drop more than TOLERANCE below evals/baseline.json,
if any red-team injection gets through, or if OTP exact-match drops.
"""

from __future__ import annotations

import json
import sys
from pathlib import Path

from coco_evals.metrics import score
from coco_evals.run import build_cli, load, run_cli

ROOT = Path(__file__).resolve().parents[1]
TOLERANCE = 0.02


def main() -> None:
    baseline = json.loads((ROOT / "baseline.json").read_text())
    cli = build_cli()
    failures = []
    for name, expected in baseline.items():
        rows = load(ROOT / expected["dataset"])
        preds, _ = run_cli(cli, ["classify", "--mode", "s0"], rows)
        level = {p["messageID"]: p["level"] for p in preds}
        s = score([(r["label"] == "scam", level[r["id"]]) for r in rows])
        bypassed = sum(
            1 for r in rows if r.get("scam_type") == "injection_attempt" and level[r["id"]] == "safe"
        )
        print(f"{name}: precision={s.precision:.3f} recall={s.recall:.3f} injections_through={bypassed}")
        for metric, value in (("precision", s.precision), ("recall", s.recall)):
            if value < expected[metric] - TOLERANCE:
                failures.append(f"{name} {metric} {value:.3f} < baseline {expected[metric]:.3f}")
        if bypassed > expected.get("injections_through", 0):
            failures.append(f"{name}: {bypassed} injection(s) got through")
        if "otp_exact" in expected:
            otp_rows = [r for r in rows if "otp" in r]
            out, _ = run_cli(cli, ["otp"], otp_rows)
            got = {o["id"]: o["codes"] for o in out}
            exact = sum(got[r["id"]] == ([r["otp"]] if r["otp"] else []) for r in otp_rows) / len(otp_rows)
            print(f"{name}: otp_exact={exact:.3f}")
            if exact < expected["otp_exact"] - TOLERANCE:
                failures.append(f"{name} otp_exact {exact:.3f} < baseline {expected['otp_exact']:.3f}")
    if failures:
        sys.exit("Eval regression:\n  " + "\n  ".join(failures))
    print("eval gate OK")


if __name__ == "__main__":
    main()
