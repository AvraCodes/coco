"""Turn the hand-labelled gold sheet (CSV) into JSONL for the eval runner.

    uv run python -m coco_evals.import_csv data/private/gold.csv   ->   data/private/gold.jsonl

Columns: channel (sms|imessage|email), sender, subject, body, label (scam|legit), scam_type, notes.
"""

from __future__ import annotations

import csv
import json
import sys
from pathlib import Path

CHANNELS = {"sms", "imessage", "email"}


def main() -> None:
    src = Path(sys.argv[1])
    rows, problems = [], []
    with src.open(newline="", encoding="utf-8") as f:
        for n, r in enumerate(csv.DictReader(f), start=2):
            body = (r.get("body") or "").strip()
            if not body:
                continue
            channel = (r.get("channel") or "sms").strip().lower()
            label = (r.get("label") or "").strip().lower()
            if channel not in CHANNELS or label not in ("scam", "legit"):
                problems.append(f"line {n}: channel must be sms|imessage|email, label scam|legit")
                continue
            row = {
                "id": f"gold-{n:04d}",
                "channel": channel,
                "sender": (r.get("sender") or "unknown").strip(),
                "body": body,
                "label": label,
                "scam_type": (r.get("scam_type") or ("none" if label == "legit" else "other")).strip(),
                "source": "gold-private",
            }
            if subject := (r.get("subject") or "").strip():
                row["subject"] = subject
            if "<" in body and ">" in body:
                row["is_html"] = True
            rows.append(row)
    if problems:
        sys.exit("\n".join(problems))
    out = src.with_suffix(".jsonl")
    out.write_text("\n".join(json.dumps(r, ensure_ascii=False) for r in rows) + "\n")
    scams = sum(r["label"] == "scam" for r in rows)
    print(f"{out}: {len(rows)} rows ({scams} scam, {len(rows) - scams} legit)")


if __name__ == "__main__":
    main()
