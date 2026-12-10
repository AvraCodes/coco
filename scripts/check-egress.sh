#!/usr/bin/env bash
# Invariant: EgressGate.swift is the only file that may open network connections.
set -euo pipefail
hits=$(grep -rlE 'URLSession|NWConnection|URLRequest\(|CFStream|WKWebView' app --include='*.swift' | grep -v '/EgressGate.swift$' || true)
if [ -n "$hits" ]; then echo "Network API used outside EgressGate:"; echo "$hits"; exit 1; fi
echo "egress invariant OK"
