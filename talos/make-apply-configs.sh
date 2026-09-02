#!/usr/bin/env bash
# Regenerate Talos machine configs with talhelper, then append the
# ExtensionServiceConfig docs (netbird/newt/cloudflared) that talhelper's
# genconfig silently drops (it only keeps the first document of the template).
#
# Usage: ./talos/make-apply-configs.sh [out-dir]
# Output: <out-dir>/apply-<hostname>.yaml  (one per node: generated base + 3 ESCs)
#
# This is the correct input for `talosctl apply-config` and for the
# `talosctl upgrade --image ...` rollout flow (see talos-cluster-ops skill).
set -euo pipefail
cd "$(dirname "$0")/.."
export PATH="$HOME/.local/share/mise/shims:$PATH"

OUT="${1:-generated}"
mkdir -p "$OUT"

# 1) Generate base configs (computes the schematic hash from talconfig.yaml)
talhelper genconfig -o "$OUT"

# 2) Re-inject etcd.advertisedSubnets + etcd.extraArgs into every generated
#    config. talhelper genconfig DROPS both fields (its schema predates them),
#    so a plain genconfig would silently unpin etcd to NetBird 100.101.0.0/16
#    on the next apply-config — the root cause of the 2026-08-27 incident.
#    Only control-plane configs carry an `etcd:` block; workers pass through
#    byte-identical. Values mirror talos/machineconfig.yaml.j2 (single source
#    of intent) — keep the two in sync.
for gen in "$OUT"/talos-cluster-k8s-*.yaml; do
    python3 - "$gen" <<'PY'
import sys, yaml
p = sys.argv[1]
with open(p) as f:
    docs = list(yaml.safe_load_all(f))
if docs and isinstance(docs[0], dict):
    etcd = docs[0].get("cluster", {}).get("etcd")
    if isinstance(etcd, dict):
        etcd["advertisedSubnets"] = ["192.168.0.0/22"]
        etcd["extraArgs"] = {"listen-metrics-urls": "http://0.0.0.0:2381"}
with open(p, "w") as f:
    f.write(yaml.safe_dump_all(docs, sort_keys=False))
PY
done

# 3) Append the extension service configs (single source: talos/*-extension.yaml)
EXTS=(talos/netbird-extension.yaml talos/newt-extension.yaml talos/cloudflared-extension.yaml)
for gen in "$OUT"/talos-cluster-k8s-*.yaml; do
    name=$(basename "$gen" .yaml | sed 's/talos-cluster-//')
    out="$OUT/apply-$name.yaml"
    cat "$gen" > "$out"
    for e in "${EXTS[@]}"; do
        cat "$e" >> "$out"
    done
    echo "wrote $out"
done
echo "Done."
echo "  extensions:  grep -c TUNNEL_TOKEN $OUT/apply-*.yaml  (must be 1 each)"
echo "  etcd pin:    grep -l 192.168.0.0/22 $OUT/apply-k8s-[012].yaml  (must list all 3 CPs)"
