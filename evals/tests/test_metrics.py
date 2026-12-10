from coco_evals.metrics import bootstrap_ci, flagged, score


def test_thresholds():
    assert flagged("scam", "suspicious") and flagged("suspicious", "suspicious")
    assert not flagged("suspicious", "scam") and not flagged("safe", "suspicious")


def test_scores():
    pairs = [(True, "scam"), (True, "safe"), (False, "suspicious"), (False, "safe"), (False, "safe")]
    s = score(pairs)
    assert (s.tp, s.fn, s.fp, s.tn) == (1, 1, 1, 2)
    assert s.precision == 0.5 and s.recall == 0.5 and abs(s.fpr - 1 / 3) < 1e-9
    assert score(pairs, "scam").fp == 0


def test_bootstrap_bounds():
    pairs = [(True, "scam")] * 8 + [(False, "safe")] * 8
    lo, hi = bootstrap_ci(pairs, lambda s: s.precision)
    assert lo == hi == 1.0
