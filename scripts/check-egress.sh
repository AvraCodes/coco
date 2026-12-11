#!/usr/bin/env bash
# Invariant: Cloud/EgressGate.swift is the only file that may open network connections (or spawn
# processes / load remote content that could). Run from the repo root.
set -euo pipefail
cd "$(dirname "$0")/.."

gate='app/Packages/CocoCore/Sources/CocoCore/Cloud/EgressGate.swift'
tokens=(
  'URLSession' 'NWConnection' 'NWListener' 'URLRequest(' 'CFStream' 'CFHTTP' 'WKWebView' 'socket('
  'Data(contentsOf:' 'String(contentsOf:' 'NSImage(contentsOf:' 'AsyncImage' 'LPMetadataProvider'
  'Process(' 'NSTask' 'do shell script'
)
# Narrow exceptions, as "path|token". Each one reads a local file URL only; keep it that way.
allow=(
  'app/Coco/App/Snapshot.swift|Data(contentsOf:'                                # snapshot fixture JSON on disk
  'app/Coco/Services/AppModel.swift|Data(contentsOf:'                           # replay JSON from disk
  'app/Packages/CocoCore/Sources/CocoCore/Cloud/ClaudeClient.swift|Data(contentsOf:'   # bundled prompts/schemas
  'app/Packages/CocoCore/Sources/CocoCore/Cloud/ClaudeClient.swift|String(contentsOf:' # bundled prompts
  'app/Packages/CocoCore/Sources/CocoCore/Cloud/Ledger.swift|Data(contentsOf:'  # the ledger's own file
)

bad=""
for t in "${tokens[@]}"; do
  while IFS= read -r file; do
    [ -z "$file" ] && continue
    [ "$file" = "$gate" ] && continue
    printf '%s\n' "${allow[@]}" | grep -qxF "$file|$t" && continue
    bad+="$file: $t"$'\n'
  done < <(grep -rlF --include='*.swift' --include='*.m' --include='*.mm' --include='*.c' --include='*.h' -e "$t" app || true)
done
if [ -n "$bad" ]; then printf 'Network-capable API used outside EgressGate:\n%s' "$bad"; exit 1; fi
echo "egress invariant OK"
