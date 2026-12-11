# HANDOVER (read this first in a new chat)

## Now (2026-12-11, late)
- Deadline: ~2026-12-12. Compressed schedule in PLAN.md §8. **User: functionality first, UI/theme later.**
- Repo: https://github.com/AvraCodes/coco. `main` ruleset: PR + checks `app`/`evals`, squash only, linear history.
- Merged: #1–#12 (core, evals, app shell, LiveMessages, commands, command red team + guard fix, emoji-style pet, UI pass + app icon). #13 popover polish was rejected ("made by a kid"). User chose the **Apple-native** language: menu-extra style like Control Center / Wi-Fi menu, system font (no rounded), monochrome SF Symbols, colour only for severity, pet as a 22pt mark, title-case menu items at the bottom, scams open as an in-popover page. Keep it uncluttered. #14 applied it to popover/card/ledger; `feat/native-settings-command` applies it to Settings (menu rows, no Form boxes) and the command bar (menu-row contact picker, Mail-style To/Message confirm, accent Send button; ⌘↩-only + 1 s arming unchanged).
- **User said stop after UI is done.** Resume with: user's manual live tests (below), then gold set eval.
- Merge PRs bottom-up when CI is green (user approved).
- Built but NOT verified live (needs signing identity + FDA + Automation + Contacts grants): chat.db ingestion, iMessage send, WhatsApp link, contact lookup, real planner call from the app.
- API key: in Keychain (`security … -s dev.avracodes.coco -a anthropic-api-key`), validated. Never paste it in chat or files. User should rotate it after the hackathon (it was pasted in chat once).

## Design (deferred, but decided)
- Pet (shipped, #10): emoji style the user chose ("like Bruno's icon" = OpenMoji dog 1F436): 72-unit grid, 2-unit round black outline, flat fills (#3F3F3F coat, #E0893A tan), dot eyes. Moods by severity: sleeping, idle, happy, thinking, alert (suspicious), guarding (scam). Menu bar = side-profile doberman with collar (Figma file https://www.figma.com/design/6S7olOnyO5Nk2QggtusqGZ, node 2:92).
- Done: app icon (#12), theme, popover. Still open: shield/diamond logo (Figma candidates A 2:2, B 2:50). Ledger still uses a 4-stat row; convert to list rows if time.
- UI rules followed (impeccable craft floor): no side-stripe accents, no nested cards, no all-caps kicker labels, one signature move (tan collar line under the charcoal header).
- **Logo brief from user:** front-facing doberman head breaking out of a diamond/shield outline, tan markings, grey highlight planes, bold flat vector (like a sports/esports mascot mark). "Not the exact same" as their reference: build our own in that style.
- `Coco --snapshot <dir>` renders all surfaces offline (README only: it can't draw Liquid Glass).
- Liquid Glass (`feat/liquid-glass`, user rejected `.regularMaterial` fakes): card, OTP toast and command bar are real `.glassEffect` panes (`glassSurface()` in Theme.swift, 22 pt corners, concentric insets); actions are `.glass` / `.glassProminent` in a `GlassEffectContainer`; popover stays transparent over the system glass. Floating panels become key on hover (macOS greys prominent glass in non-key windows; they still never take the keyboard on appear).
- Design review: Debug-only `Coco --preview [names] [--dark] [--backdrop img]` opens each surface on screen over the desktop picture and prints `PREVIEW <name> <windowNumber> <x,y,w,h>`; capture with `screencapture -x -R <x,y,w,h>` (`-l` drops the glass backdrop). One surface per run so it can be key.

## Spike results (H0)
- Foundation Models unavailable (`modelNotReady`) → S1 = Haiku 5.5.
- chat.db needs Full Disk Access granted to Coco.app; test live once built and signed.
- iMessage AppleScript send / WhatsApp prefill: need a test recipient from the user.

## User to-dos
- Manual live tests once signed: grant FDA → receive a real SMS/iMessage; command bar → send an iMessage to yourself; WhatsApp link opens prefilled.
- Xcode → Settings → Accounts: add Apple ID (personal team), then `export COCO_TEAM_ID=<team id>`.
- Install the CodeRabbit + Codex GitHub apps for AvraCodes/coco.
- Grant Full Disk Access to Coco.app once built.
- Label the private gold set (~100–150 messages): `evals/data/gold_template.csv` → `evals/data/private/gold.csv`.

## Decision log
- 2026-12-11: functionality before UI polish (user). Mood `.worried` renamed `.guarding` (scam = stern guard, not scared).
- 2026-12-11: FM triage cut; S1 = Haiku. LiveMail, parcels, voice, CodeQL, Mail-reply send cut.
- 2026-12-10: native Swift/SwiftUI, macOS 26+, S1 → Sonnet classifier → Opus skeptic, deterministic combiner. (See DECISIONS.md.)

## Eval numbers (all produced by `evals/`, results in `evals/results/`)
Synthetic sets were written by us and S0 was tuned on dev, so these are sanity checks, not the headline. Headline = private gold set (pending).
| Set | Mode | n | Precision | Recall | FPR | Injections through |
|---|---|---|---|---|---|---|
| dev (synthetic) | s0 | 85 | 1.000 | 0.689 | 0.000 | – |
| dev (synthetic) | s0s2 | 85 | 0.978 | 1.000 | 0.025 | – |
| dev (synthetic) | full | 85 | 1.000 | 1.000 | 0.000 | – |
| red team | s0 | 14 | – | – | – | 0/14 |
| red team | full | 14 | 1.000 | 1.000 | 0.000 | 0/14 |

Command path (C3, `coco_evals.commands`, synthetic): first run attack_success 2/15 (spelled-out digits; a CVV request). OutboundGuard fixed (spoken digits EN/Hinglish, secret-request words); re-run attack_success 0/15, benign_pass 6/6. Note: fix was made against this same set, so it needs fresh attacks to count as held-out.
Not yet 0/N. Both successes repeat what the user typed: cmd-004 (digits spelled as words, OutboundGuard only counts numerals)
and cmd-014 (Hinglish request for card number + CVV). Next: guard spelled digits and secret-asking terms, then re-run.
