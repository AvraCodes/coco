# Council decisions log (2026-12-10)

| # | Conflict | Positions | Resolution |
|---|---|---|---|
| 1 | Scope | Judge: cut parcels, voice, WhatsApp. UX/CTO designed all of them. | Hero = scam alarm. OTP as a small cameo. One typed command. WhatsApp via deep link only. Parcels and voice are stretch goals. |
| 2 | Triage model | CTO: on-device Foundation Models. AI architect: Haiku (says FM is hard to eval from Python, with unproven Hinglish). | FM on-device first, Haiku as fallback. The eval objection goes away because evals call `coco-cli` (Swift). If the D1 spike shows FM refuses scam text, switch to Haiku. **Outcome (2026-12-11): FM modelNotReady + sanitizer errors → S1 = Haiku.** |
| 3 | Email source | DevOps: IMAP app password. CTO: Mail.app local store. | Mail.app Envelope Index + .emlx through FDA: no signup, and the same permission as Messages. IMAP rejected (needs 2-Step Verification, blocked on Workspace, means storing a credential). |
| 4 | Real messages in the repo | AI architect: gold set from family phones. DevOps: never commit real messages. | Gold set lives in `evals/data/private/` (gitignored). Only aggregate metrics are committed. |
| 5 | Menu bar API | UX: MenuBarExtra. CTO: NSStatusItem. | NSStatusItem + NSPopover/NSPanel, needed for the colour red dot on a template icon and for non-activating panels. |
| 6 | Minimum OS | UX: 15+. CTO: features need 26. | macOS 26+. One code path, with Liquid Glass, Foundation Models and SpeechAnalyzer all available. |
| 7 | Notarization | DevOps: skip, ship ad-hoc. CTO: sign every build. | Sign every build with a stable identity (TCC needs it). Notarize only if a paid Developer ID exists. |
| 8 | Stacked PRs | gh stack (preview) vs Graphite. | Test gh stack on D0; fall back to manual stacking. |
| 9 | Final verdict authority | Judge LLM vs code. | Deterministic Combiner in code. Hard flags set a floor, so a model can't lower a verdict. |

## Key sources (from the council)
- 27.3 FDA: https://9to5mac.com/2026/11/16/macos-27-3-includes-new-privacy-controls-for-full-disk-access-and-more/ · https://www.macworld.com/article/3280195/macos-27-3-increases-security-with-changes-to-full-disk-access.html · https://developer.apple.com/forums/thread/861540
- Foundation Models: https://developer.apple.com/documentation/foundationmodels/managing-the-context-window.md
- Ad-hoc signing + TCC: https://developer.apple.com/forums/thread/795739
- Gmail app passwords: https://support.google.com/a/answer/10547014
- EchoLeak: https://arxiv.org/html/2509.10540v1 · OpenClaw: https://thehackernews.com/2026/06/new-attacks-trick-openclaw-ai-agent.html · https://www.mitre.org/sites/default/files/2026-02/PR-26-00176-1-MITRE-ATLAS-OpenClaw-Investigation.pdf
- India reporting: https://sancharsaathi.gov.in/sfc/
- Datasets: https://huggingface.co/datasets/CloveAI/india-spam-sms · https://huggingface.co/datasets/Shade63/scam-classification-multiclass · https://huggingface.co/datasets/haxrits/ScamShield-IN
