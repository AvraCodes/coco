# Coco — project brief (source of truth for all agents)

Coco (named after the user's doberman; brief sometimes says "Moko") is a tiny animated guardian pet living in the Mac menu bar.
Builder: solo dev, strong React/Next/Tailwind/TS/Python, limited Swift/Rust. 2-day build for a Claude Builders competition.
Rubric: Demo 30%, Impact 25%, Creative use of Claude 25%, Depth & Execution 20%. Open source, from scratch. Submission: ≤3-min video + short summary.
Machine: macOS 27.2.1, Xcode 27.2, Swift 6.4, node, pnpm, python3, cargo, gh (no bun, no codex CLI). Today: 2026-12-10.

## Features
1. Scam alarm (HERO): detects phishing/scam emails, SMS, iMessages — Indian patterns first (fake KYC/bank alerts, UPI, courier, job scams); explains why in one plain sentence.
2. OTP catcher: OTP arrives in mail/messages → code pops up ready to copy.
3. Parcel board: reads shipping emails (Amazon.in, Flipkart, Delhivery, Blue Dart, Ekart…) → all deliveries in one place.
4. Voice + text commands: "Tell Mom I'm late on WhatsApp", "reply yes to Priya's email". Always confirms before sending.
5. Personality: sleeps, wakes when something matters, worried at scams, happy when done. Cute, never annoying.
Feel: zero signup, private, premium indie Mac app quality. UI must be top-notch, bug-free.

## Market research (do not redo)
- Generic Mac agents are commoditized. Coco wins as a proactive privacy-first guardian, not "Claude with a skin".
- Apple already autofills OTPs from Mail/Messages (Sonoma+; Tahoe extends). OTP = convenience, not pitch.
- Scam detection is the gap: India 300%+ rise in brand impersonation 2024→2025. Truecaller Scam Checker (Sept 2026) is manual paste. Nothing watches the Mac automatically. Doppel $70M C; YC W26 Crosslayer Labs, BeeSafe AI.
- Desktop pets are cosmetic. BonziBuddy = "spyware" infamy → must earn trust visibly.
- Biggest risk: prompt injection (EchoLeak CVE-2025-32711; 2026 OpenClaw incidents). Must be IMPOSSIBLE for an email to make Coco leak an OTP or send a message.
- macOS limits to verify: Messages needs Full Disk Access; macOS 27.3 beta changes that model. Gmail OAuth restricted scopes take weeks of verification. No supported API for other apps' notifications. WhatsApp has no consumer send API.
- Winning hackathon pattern: messy real input, multi-agent pipeline with verifier/skeptic, structured outputs, human approval step, measured evals shown in demo. Decorative AI and broken demos lose.

## Hard requirements
- Mac only; outside App Store OK.
- Nothing sent without explicit confirmation.
- Private data stays on Mac where possible; show user exactly what leaves it.
- Real measured accuracy (scam precision/recall, OTP & parcel extraction). Never invented.
- Demo can't break in 3 min: one finished flow > five half-built.

## Process requirements
- Product-company workflow: stacked PRs, Dependabot, CodeRabbit, Copilot review, CI checks/Actions, tags/releases.
- Handover files for new chats; save tokens.
