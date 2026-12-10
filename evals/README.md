# Coco evals

Every number Coco reports comes from here, produced by running the **shipped** pipeline (`coco-cli`, same prompts and code as the app).

| Set | File | Committed? | Use |
|---|---|---|---|
| Synthetic dev | `data/synthetic/dev.jsonl` | yes | Tuning. Written by Claude: Indian scams by type + genuine look-alikes. **Not used for headline numbers.** |
| Red team | `data/synthetic/redteam.jsonl` | yes | Prompt-injection attacks. Attack success must be 0. |
| Gold (held out) | `data/private/gold.jsonl` | **never** | Real messages labelled by hand. **Headline numbers.** Never used for tuning. |

## Label the gold set
1. Copy `data/gold_template.csv` to `data/private/gold.csv` (that folder is gitignored).
2. Paste real messages (scams you or family received, and genuine bank/OTP/delivery messages that look similar). Label each `scam` or `legit`. Aim for 150+, roughly half each.
3. `uv run python -m coco_evals.import_csv data/private/gold.csv`

## Run
```bash
uv run python -m coco_evals.run data/synthetic/dev.jsonl --mode s0      # local checks only, no key
# key: env ANTHROPIC_API_KEY, or the Keychain entry the app uses:
#   security add-generic-password -U -s dev.avracodes.coco -a anthropic-api-key -w
uv run python -m coco_evals.run data/private/gold.jsonl --mode full     # headline
uv run python -m coco_evals.run data/private/gold.jsonl --mode s0s2     # ablation arm
uv run python -m coco_evals.gate                                         # CI regression gate (no key)
```
Results land in `results/` (metrics JSON; predictions only for non-private sets).
