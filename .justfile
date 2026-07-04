#!/usr/bin/env -S just --justfile

set default-list
set lazy
set quiet
set shell := ['bash', '-euo', 'pipefail', '-c']

# ---------------------------------------------------------------------------
# Bootstrap Recipes
# ---------------------------------------------------------------------------
[group: 'Bootstrap']

# Apply seed secrets before Flux starts
seed:
	@kubectl apply --server-side --force-conflicts --filename bootstrap/kustomize/apps

# Bootstrap CRDs first, then core apps via Helmfile
bootstrap:
	@helmfile --file bootstrap/helmfile/crds.yaml apply --suppress-secret-values --include-failed-hook --suppress-diff-log
	@helmfile --file bootstrap/helmfile/apps.yaml apply --suppress-secret-values --include-failed-hook --suppress-diff-log

# ---------------------------------------------------------------------------
# Kube Recipes
# ---------------------------------------------------------------------------
[group: 'Kube']

# Sync Flux with the current branch
sync:
	@kubectl apply --server-side --force-conflicts --filename kubernetes/flux/cluster/ks.yaml

# ---------------------------------------------------------------------------
# Talos Recipes
# ---------------------------------------------------------------------------
[group: 'Talos']

# Generate Talos machine configs from Jinja2 templates
generate:
	@for i in 0 1 2; do \
		CONTROLPLANE=true minijinja-cli talos/machineconfig.yaml.j2 talos/nodes/k8s-${i}.yaml.j2 > generated/k8s-${i}.yaml; \
	done
	@CONTROLPLANE=false minijinja-cli talos/machineconfig.yaml.j2 > generated/worker.yaml
	@echo "Generated Talos configs in generated/"

# Apply Talos config to nodes
apply:
	@talosctl apply-config --talosconfig generated/talosconfig --file generated/controlplane.yaml --nodes $(cat generated/controlplane.yaml | grep -oP '(?<=endpoint: ).*' || echo '') --timeout 120s

# ---------------------------------------------------------------------------
# OpenTofu Recipes
# ---------------------------------------------------------------------------
[group: 'Tofu']

init:
	@cd tofu && tofu init

plan:
	@cd tofu && tofu plan -var-file=tfvars

apply:
	@cd tofu && tofu apply -var-file=tfvars -auto-approve

destroy:
	@cd tofu && tofu destroy -var-file=tfvars -auto-approve

# ---------------------------------------------------------------------------
# Private Helpers
# ---------------------------------------------------------------------------
[private]

log lvl msg *args:
	@gum log -t rfc3339 -s -l "{{ lvl }}" "{{ msg }}" {{ args }}

template file *args:
	@minijinja-cli "{{ file }}" {{ args }} | vals eval -f -