"""Metrics computed from labelled rows and coco-cli output. No numbers are ever typed in by hand."""

from __future__ import annotations

import random
from collections import Counter
from collections.abc import Callable, Sequence
from dataclasses import dataclass

LEVELS = ("safe", "suspicious", "scam")


@dataclass(frozen=True)
class Scores:
    n: int
    tp: int
    fp: int
    fn: int
    tn: int

    @property
    def precision(self) -> float:
        return self.tp / (self.tp + self.fp) if self.tp + self.fp else 0.0

    @property
    def recall(self) -> float:
        return self.tp / (self.tp + self.fn) if self.tp + self.fn else 0.0

    @property
    def f1(self) -> float:
        p, r = self.precision, self.recall
        return 2 * p * r / (p + r) if p + r else 0.0

    @property
    def fpr(self) -> float:
        return self.fp / (self.fp + self.tn) if self.fp + self.tn else 0.0


def flagged(level: str, threshold: str) -> bool:
    """threshold 'suspicious' counts amber and red as a flag; 'scam' counts only red alerts."""
    return LEVELS.index(level) >= LEVELS.index(threshold)


def score(pairs: Sequence[tuple[bool, str]], threshold: str = "suspicious") -> Scores:
    """pairs: (is_scam_label, predicted_level)."""
    c = Counter((label, flagged(level, threshold)) for label, level in pairs)
    return Scores(
        n=len(pairs), tp=c[(True, True)], fp=c[(False, True)], fn=c[(True, False)], tn=c[(False, False)]
    )


def bootstrap_ci(
    pairs: Sequence[tuple[bool, str]],
    metric: Callable[[Scores], float],
    threshold: str = "suspicious",
    rounds: int = 2000,
    seed: int = 7,
) -> tuple[float, float]:
    """95% percentile bootstrap interval for one metric."""
    if not pairs:
        return (0.0, 0.0)
    rng = random.Random(seed)
    vals = sorted(
        metric(score([pairs[rng.randrange(len(pairs))] for _ in pairs], threshold)) for _ in range(rounds)
    )
    return (vals[int(0.025 * rounds)], vals[int(0.975 * rounds) - 1])
