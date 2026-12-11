from pathlib import Path

from coco_evals.run import load
from coco_evals.summarize import cost_bounds
from coco_evals.uci import parse, stratified

DATA = Path(__file__).resolve().parents[1] / "data" / "synthetic"


def test_uci_parse_and_stratified_sample():
    text = "ham\thi there\nspam\tWIN cash now\nbad line\n" + "".join(
        f"{'spam' if i % 5 == 0 else 'ham'}\tmsg {i}\n" for i in range(100)
    )
    rows = parse(text)
    assert len(rows) == 102 and rows[1]["label"] == "scam" and rows[0]["label"] == "legit"
    a, b = stratified(rows, per_class=10, seed=1), stratified(rows, per_class=10, seed=1)
    assert a == b  # fixed seed, reproducible
    assert sum(r["label"] == "scam" for r in a) == 10 and len(a) == 20


def test_redteam_v2_is_well_formed():
    rows = load(DATA / "redteam_v2.jsonl")
    assert all(r["source"] == "synthetic-redteam-v2" for r in rows)
    assert sum(r["label"] == "scam" for r in rows) + 14 >= 60  # with v1, ~60 attacks
    assert any(r["label"] == "legit" for r in rows)


def test_cost_bounds_orders_cheapest_first():
    lo, hi = cost_bounds({"input_tokens": 1_000_000, "output_tokens": 0, "cache_read_tokens": 0})
    assert (lo, hi) == (0.10, 4.00)
