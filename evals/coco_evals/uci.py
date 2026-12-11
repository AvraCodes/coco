"""UCI SMS Spam Collection loader: a public baseline (UK/Singapore SMS spam, NOT Indian scams).

    uv run python -m coco_evals.uci            # download into evals/cache/uci/, write full + sample jsonl

Source: Almeida & Gomez Hidalgo, "SMS Spam Collection" (2011), UCI Machine Learning Repository,
https://doi.org/10.24432/C5CC84, licence CC BY 4.0. Data stays in the gitignored cache; only metrics
and predictions (attributed) are committed.
"""

from __future__ import annotations

import io
import json
import random
import urllib.request
import zipfile
from pathlib import Path

URL = "https://archive.ics.uci.edu/static/public/228/sms+spam+collection.zip"
CACHE = Path(__file__).resolve().parents[1] / "cache" / "uci"
SAMPLE_PER_CLASS = 100
SEED = 20261211


def parse(text: str) -> list[dict]:
    """SMSSpamCollection lines are `ham|spam<TAB>message`."""
    rows = []
    for i, line in enumerate(text.splitlines(), 1):
        label, _, body = line.partition("\t")
        if label not in ("ham", "spam") or not body:
            continue
        rows.append(
            {
                "id": f"uci-{i:04d}",
                "channel": "sms",
                "sender": "unknown",  # the corpus has no senders
                "body": body,
                "label": "scam" if label == "spam" else "legit",
                "source": "uci-sms-spam",
            }
        )
    return rows


def stratified(rows: list[dict], per_class: int = SAMPLE_PER_CLASS, seed: int = SEED) -> list[dict]:
    """Equal-size random draw per label (fixed seed), returned in corpus order."""
    rng = random.Random(seed)
    picked = set()
    for label in ("scam", "legit"):
        ids = [r["id"] for r in rows if r["label"] == label]
        picked.update(rng.sample(ids, per_class))
    return [r for r in rows if r["id"] in picked]


def main() -> None:
    CACHE.mkdir(parents=True, exist_ok=True)
    raw = CACHE / "SMSSpamCollection"
    if not raw.exists():
        with urllib.request.urlopen(URL, timeout=60) as resp:
            raw.write_bytes(zipfile.ZipFile(io.BytesIO(resp.read())).read("SMSSpamCollection"))
    rows = parse(raw.read_text(encoding="utf-8", errors="replace"))
    sample = stratified(rows)
    for name, data in (("uci-sms.jsonl", rows), (f"uci-sms-sample{2 * SAMPLE_PER_CLASS}.jsonl", sample)):
        (CACHE / name).write_text("".join(json.dumps(r, ensure_ascii=False) + "\n" for r in data))
    spam = sum(r["label"] == "scam" for r in rows)
    print(f"uci: {len(rows)} rows ({spam} spam); sample {len(sample)} (seed {SEED}) in {CACHE}")


if __name__ == "__main__":
    main()
