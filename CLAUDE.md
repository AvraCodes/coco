# Coco: agent instructions

Read `docs/HANDOVER.md` first (current state, next tasks). The plan is `docs/PLAN.md`. If `graphify-out/` exists, query the graph before grepping.

## Layout
- `app/project.yml`: XcodeGen spec (the `.xcodeproj` is generated, never committed)
- `app/Coco/`: thin macOS app (UI, entitlements)
- `app/Packages/CocoCore/`: all logic + `coco-cli` (used by evals) + tests
- `app/Packages/CocoCore/Sources/CocoCore/Resources/Prompts/`: prompts, JSON schemas, `manifest.json` (model/effort per stage), bundled into the app and coco-cli
- `evals/`: Python harness (uv). `evals/data/private/` is gitignored: real messages never get committed

## Commands
- Core tests: `swift test --package-path app/Packages/CocoCore`
- App: `xcodegen generate --spec app/project.yml && xcodebuild -project app/Coco.xcodeproj -scheme Coco build`
- Lint: `swiftlint --strict && swiftformat --lint .`
- Evals: `cd evals && uv run ruff check && uv run pytest`
- Egress invariant: `scripts/check-egress.sh`

## Hard rules (never break these)
1. All network traffic goes through `EgressGate` (CI enforces this).
2. LLM calls that see message content have no tools; on parse failure, refusal or error, the pipeline falls back to the local verdict (`offline`).
3. The planner takes `UserUtterance` only. Message bodies never reach it.
4. Nothing is sent without the confirm sheet. OTPs never enter LLM context.
5. Never invent eval numbers; only report what `evals/` produced.

## Workflow
Branch per change, conventional commits, small stacked PRs (max 3 deep) into `main`, squash merge. Update `docs/HANDOVER.md` at every checkpoint.
