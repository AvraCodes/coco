Coco is a macOS menu-bar app that reads untrusted email/SMS. When reviewing, flag as high priority:
- any network API (URLSession, NWConnection, WKWebView) outside `EgressGate.swift`
- any LLM request that sees message content and has `tools`, or whose output is used without schema validation
- any path where message content reaches the command planner (it must take `UserUtterance` only)
- any send that does not go through the confirm sheet; any OTP value reaching a prompt or log
- eval numbers written by hand instead of produced by `evals/`
