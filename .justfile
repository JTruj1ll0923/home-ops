#!/usr/bin/env -S just --justfile

set default-list
set lazy
set quiet
set shell := ['bash', '-euo', 'pipefail', '-c']

# ---------------------------------------------------------------------------
# Bootstrap Recipes
# ---------------------------------------------------------------------------
# Apply seed secrets before Flux starts. Build with kustomize first:
# kubectl apply -f <dir> would try to apply the Flux Kustomization
# resources before their CRDs exist.
[group: "Bootstrap"]
seed:
	@SOPS_AGE_KEY_FILE="$HOME/.config/sops/age/keys.txt" sops -d bootstrap/kustomize/apps/flux-system/secret.sops.yaml | kubectl apply --server-side --force-conflicts -f -
	@kustomize build bootstrap/kustomize/apps | kubectl apply --server-side --force-conflicts -f -

# Bootstrap CRDs first, then core apps via Helmfile
# (helmfile v1.7.x: no --include-crds/--include-failed-hook/--suppress-diff-log;
# CRDs are installed by default unless --skip-crds; use --no-hooks for the
# CRDs-only phase and --suppress-diff to quiet helm-diff on installs)
bootstrap:
	@helmfile --file bootstrap/helmfile/crds.yaml apply --no-hooks --suppress-secrets --skip-diff-on-install
	@helmfile --file bootstrap/helmfile/apps.yaml apply --suppress-secrets --suppress-diff

# ---------------------------------------------------------------------------
# Kube Recipes
# ---------------------------------------------------------------------------
# Sync Flux with the current branch
[group: "Kube"]
sync:
	@kubectl apply --server-side --force-conflicts --filename kubernetes/flux/cluster/ks.yaml

# ---------------------------------------------------------------------------
# Talos Recipes
# ---------------------------------------------------------------------------
# Generate Talos machine configs from Jinja2 templates
[group: "Talos"]
generate:
	@mkdir -p generated
	@SCHEMATIC=$(cat talos/schematic.yaml.j2 | sha256sum | cut -d' ' -f1) CONTROLPLANE=true minijinja-cli --env --format json talos/machineconfig.yaml.j2 talos/nodes/k8s-0.json | vals eval > generated/k8s-0.yaml
	@SCHEMATIC=$(cat talos/schematic.yaml.j2 | sha256sum | cut -d' ' -f1) CONTROLPLANE=true minijinja-cli --env --format json talos/machineconfig.yaml.j2 talos/nodes/k8s-1.json | vals eval > generated/k8s-1.yaml
	@SCHEMATIC=$(cat talos/schematic.yaml.j2 | sha256sum | cut -d' ' -f1) CONTROLPLANE=true minijinja-cli --env --format json talos/machineconfig.yaml.j2 talos/nodes/k8s-2.json | vals eval > generated/k8s-2.yaml
	@SCHEMATIC=$(cat talos/schematic.yaml.j2 | sha256sum | cut -d' ' -f1) CONTROLPLANE=false minijinja-cli --env --format json talos/machineconfig.yaml.j2 | vals eval > generated/worker.yaml
	@echo "Generated Talos configs in generated/"

# Apply Talos config to nodes
apply:
	@echo "Applying to control-plane nodes..."
	@talosctl apply-config --talosconfig generated/talosconfig --file generated/k8s-0.yaml --nodes talos-cp-01 --timeout 120s
	@talosctl apply-config --talosconfig generated/talosconfig --file generated/k8s-1.yaml --nodes talos-cp-02 --timeout 120s
	@talosctl apply-config --talosconfig generated/talosconfig --file generated/k8s-2.yaml --nodes talos-cp-03 --timeout 120s
	@echo "Applying to worker nodes..."
	@talosctl apply-config --talosconfig generated/talosconfig --file generated/worker.yaml --nodes talos-wrk-01 --timeout 120s
	@talosctl apply-config --talosconfig generated/talosconfig --file generated/worker.yaml --nodes talos-wrk-02 --timeout 120s

# ---------------------------------------------------------------------------
# Secrets Recipes
# ---------------------------------------------------------------------------
# Decrypt-check every tracked *.sops.yaml (fails if any recipient/key is wrong)
[group: "Secrets"]
sops-check:
	@{ git ls-files | grep '\.sops\.yaml$' | grep -vx '.sops.yaml' || true; } | SOPS_AGE_KEY_FILE="$HOME/.config/sops/age/keys.txt" xargs -r -n1 sh -c 'sops -d "$0" >/dev/null'

# Edit a sops file in place (decrypts, edits, re-encrypts)
sops-edit file:
	@SOPS_AGE_KEY_FILE="$HOME/.config/sops/age/keys.txt" sops "{{ file }}"

# ---------------------------------------------------------------------------
# OpenTofu Recipes
# ---------------------------------------------------------------------------
[group: "Tofu"]
tofu-init:
	@cd tofu && tofu init

tofu-plan:
	@cd tofu && tofu plan -var-file=tofu.tfvars

tofu-apply:
	@cd tofu && tofu apply -var-file=tofu.tfvars -auto-approve

tofu-destroy:
	@cd tofu && tofu destroy -var-file=tofu.tfvars -auto-approve

tofu-untaint:
	@cd tofu && tofu untaint null_resource.download_iso && tofu untaint null_resource.create_netbird_bridge

# ---------------------------------------------------------------------------
# Private Helpers
# ---------------------------------------------------------------------------
[private]
log lvl msg *args:
	@gum log -t rfc3339 -s -l "{{ lvl }}" "{{ msg }}" {{ args }}

template file *args:
	@minijinja-cli "{{ file }}" {{ args }} | vals eval -f -