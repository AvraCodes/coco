# Security

Coco reads untrusted messages, so its safety rests on structure, not prompts:

1. One network call site (`EgressGate`), allowlisted to `api.anthropic.com`. It blocks any payload containing a known OTP and logs every call to the visible ledger.
2. The models that read messages have no tools and return schema-validated JSON only.
3. The command planner only accepts the user's own words (`UserUtterance`), never message bodies.
4. Sending happens only in native code, after a confirm sheet that shows the exact recipient and text.
5. Links in messages are never fetched.

Report vulnerabilities privately via GitHub Security Advisories on this repo.
