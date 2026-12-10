# HANDOVER (read this first in a new chat)

## Now
- Deadline: ~2026-12-12 (24h from approval). Compressed schedule in PLAN.md §8.
- Repo: https://github.com/AvraCodes/coco (public, MIT). `main` has a ruleset: PR + checks `app`/`evals`, squash only, linear history, Copilot auto-review.
- PR #1 `chore/scaffold`: app shell, CocoCore + coco-cli, evals, CI, bots. All checks green locally.
- gh-stack extension installed and working.

## Spike results (H0)
- Foundation Models: **unavailable on this Mac** (`modelNotReady`); requests fail in SensitiveContentAnalysisML (error 15). → **Cut FM triage; S1 = Haiku 5.5** behind S0 heuristics.
- chat.db: terminal has no FDA ("authorization denied"). Test the attributedBody decode once Coco.app (or the terminal) has FDA.
- iMessage AppleScript send and WhatsApp prefill: need a test recipient from the user; do this in H11–13.

## Next 3
1. Merge PR #1 once CI is green.
2. H1–4: CocoCore pipeline (stacked PRs: models+Replay → Normalizer/Redactor/S0 → EgressGate/Ledger/Claude client → S2/S3 + Combiner + coco-cli).
3. Give the user the gold-set labeling sheet (~150 private messages).

## User to-dos
- Xcode → Settings → Accounts: add Apple ID (personal team), then `export COCO_TEAM_ID=<team id>`.
- Install the CodeRabbit + Codex GitHub apps for AvraCodes/coco.
- Grant Full Disk Access (to Coco.app once built, or temporarily to VS Code for the decode spike).

## User answers (2026-12-11)
- Scope approved as planned (parcels and voice are stretch).
- Signing: free Apple ID personal team (stable dev signing; release = zip, right-click → Open; no notarization).
- Codex = the ChatGPT Codex GitHub app (`@codex review` on PRs) for mechanical review.
- gstack: install Core-10.

## Decision log
- 2026-12-11: FM triage cut (model not ready); S1 = Haiku. Deadline compressed to 24h; LiveMail, parcels, voice, CodeQL, Mail-reply send cut.
- 2026-12-10: native Swift/SwiftUI, macOS 26+, Mail.app local store, FM triage → Sonnet classifier → Opus skeptic, deterministic combiner. (See DECISIONS.md.)

## Eval numbers
_none yet_
