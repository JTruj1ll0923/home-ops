# Status handoff — home Talos cluster GitOps (2026-09-02)

## Architecture decision + thought experiment (for the NEXT cluster build)

**This cluster's CNI/DNS decision: OPTION A — keep it.** Cilium + CoreDNS are
Helm/Flux-managed apps (`cni: name: none` on all 5 nodes; cilium + coredns in
`kubernetes/apps/kube-system/`). Talos is a bare platform. Chosen 2026-09-02.

Why the *current* bootstrap feels hard (true under EVERY option, one-time):
1. Mid-migration — machineconfig was flipped to `cni:none / coreDNS:disabled /
   proxy:disabled` ~18d ago, but the original bootstrap's flannel DS, kube-proxy
   DS, coredns SA/CM/DS + `kube-dns` svc are still running and unowned.
2. Helm 4 won't adopt those un-labeled orphans
   (`ServiceAccount "coredns" cannot be imported … missing
   app.kubernetes.io/managed-by: Helm`). Needs deliberate delete-then-recreate.
3. Live swap on a running cluster (Cilium `cni.exclusive:false` coexists w/
   flannel until proven healthy, then flannel is removed).
4. Repo bugs stacked on top: coredns `clusterIP: 10.43.0.10` (outside
   `10.96.0.0/12` — must be `10.96.0.10`), kube-prometheus-stack in failed state,
   netbird private chart w/o pull secret.

**THOUGHT EXPERIMENT (user's idea, record for future cluster builds):**
Make Talos *own* the CNI at bootstrap, then hand off to Flux once it's up.
Concretely: machineconfig ships Cilium (either native `cni: name: cilium`, or
`cni: name: none` + `cluster.inlineManifests` [v1.13 name; v1.14+ is
`KubeInlineManifestConfig`] embedding a full `cilium.yaml`) so nodes are
networked at minute-one. Then: (a) get the Flux/Helm-managed Cilium in place
(same name `cilium-agent` DS in kube-system → delete-then-install, or Helm
`--take-ownership` to adopt), (b) remove `inlineManifests` from the config so
Flux is sole owner.
- GOOD: no chicken-and-egg at all (node networked before Flux exists); Cilium
  version pinned to the Talos release; matches "Talos = platform" mental model;
  IPAM is etcd-based so existing pods keep IPs through the handoff (near-
  transparent cutover).
- EDGE/RISK: the objects live in Talos's bootstrap-manifest inventory — when you
  drop `inlineManifests` from the config, Talos reconciles and may *delete* the
  objects that are now Helm-owned → a race. Verify prune-on-config-change on a
  1-node QEMU first. And it only helps the *first* build; every rebuild
  re-runs the handoff.
- COUNTERPOINT: this repo already installs Cilium as the FIRST release in
  `bootstrap/helmfile/apps.yaml` (before flux-operator/flux-instance), so a
  fresh build is networked within minutes with NO machineconfig surgery. The
  inlineManifests variant mainly closes that first few minutes and adds a
  second Cilium code path. Net: a nice future optimization, not a blocker.

Reference implementation to crib from (live, same stack):
`github.com/greyrock-labs/home-ops` — Talos + Flux 0.58 (flux-operator +
flux-instance OCI), Cilium 1.19 + coredns as Flux apps, `cni` NOT in the
machineconfig (KubeNetworkConfig only), bootstrap via helmfile. Notable:
  - Their `cluster-apps` Kustomization points at `./kubernetes/apps` with NO
    top-level `kustomization.yaml`, and it works — kustomize-controller
    AUTO-GENERATES the kustomization (verified: kustomize CLI fails without it,
    but the Flux controller's `generate()` handles the missing file). Same for
    `kubernetes/flux/cluster/` (only ks.yaml, no kustomization.yaml).
  - So the "missing kustomization.yaml" items are NOT blockers for Flux; only
    a concern for `kustomize`-CLI CI validation.
  - Their bootstrap gates `base` on `api-ready` + `nodes-ready` (waits for
    kube-apiserver readyz AND node Ready, which only flips once the CNI is
    healthy) before running the apps helmfile — worth copying so Cilium is
    proven before dependent apps deploy.
  - Cilium `cni.exclusive:false`, `k8sServicePort:7445` (kubePrism), `bpf
    datapathMode:netkit` — matches ours.


## Where we are
The Aug 26/27 etcd-recovery work is **committed and pushed**. The cluster is fully
GitOps-manageable: the remote repo has everything Flux needs.

- Remote: `github.com:JTruj1ll0923/home-ops` — branch **`main`**, HEAD **`ded3a7a`**
- All **45 commits GPG-signed** with key `C3128FF64C5AE7D3CCBB154E723E141CBC902134`
  (the Gitea-verified key; the old `6F59C2A8…` key is retired). GitHub will show
  Verified on every commit.
- **Flux deploy key registered and verified**: `/tmp/flux-deploykey` (ed25519)
  successfully ran `git ls-remote git@github.com:JTruj1ll0923/home-ops.git`.
  The same key is baked into `bootstrap/kustomize/apps/flux-system/secret.yaml`
  (identity + github.com host key) — that commit is `ded3a7a`.
- Big files purged from history: `metal-amd64.iso` (320 MB) + July
  `etcd-full-20260713-225228/` backup dir. Repo pack is 172 KB. Files still on disk.
- `generated/kubeconfig` committed containing ONLY the `admin@talos-cluster` context.

## What is NOT done yet
1. **Flux is not installed on the cluster** (no `flux-system` ns, no CRDs; K8s
   v1.36.2 / Talos v1.13.7, 5 nodes Ready).
2. Cilium swap (Flannel → Cilium) — defined in
   `kubernetes/apps/kube-system/cilium/` (podSubnets 10.244.0.0/16), will come
   **via Flux** once Flux is live.
3. The ~20-app stack under `kubernetes/apps/` (incl. newt, Pangolin via newt,
   Traefik, cloudflared, etc.) — all managed by Flux once it's up.
4. ~~git-crypt (deferred)~~ → **SOPS+age shipped 2026-12-16** — see
   "SOPS secrets" below.
5. Out-of-LAN joining: **workers only** for now (NetBird, auto-join); the
   remote-control-plane path is documented in `docs/adding-nodes.md`. etcd stays
   LAN-pinned at 192.168.0.0/22.

## Next session: bootstrap Flux
Decision still to make: how to get Flux running first —
  - Option A: apply the `bootstrap/kustomize/` seed
    (flux-system ns + deploy-key secret + flux-instance HelmRelease) directly
    with `kubectl apply -k bootstrap/kustomize` (or `talosctl apply`), letting
    the HelmRelease install Flux itself. Simple, matches what's committed.
  - Option B: Flux Operator on the Talos side (more machinery).
Option A is the path the committed files expect.

After Flux is up: verify it reconciles `kubernetes/flux/cluster/ks.yaml` →
`./kubernetes/apps`, watch the Cilium swap, then let the app stack come up.

## SOPS secrets (shipped 2026-12-16)

- sops 3.13 + age, recipients = age keys only (`.sops.yaml`). In-cluster
  decryption: kustomize-controller `--sops-age-secret` + `sops-age-key`
  Secrets (data key `sops.agekey`) in flux-system, netbird-system, network.
- **Age key rotated 2026-12-16** — old key at
  `~/.config/sops/age/keys.txt.20261216.old`; all `*.sops.yaml` re-encrypted.
  This host's sops does NOT auto-discover the key file: export
  `SOPS_AGE_KEY_FILE=~/.config/sops/age/keys.txt`, or use `just sops-check`
  / `just sops-edit FILE` (recipes bake the env in).
- Talos: `talconfig.yaml` `secretPath: secrets.sops.yaml` (talhelper decrypts
  natively); plaintext `secrets.yaml` stays gitignored.
- App secrets = sops Secrets with `encrypted-regex: stringData`, decrypted by
  Flux: `netbird-client`, `cloudflare-tunnel-token`, `netbird-auth` (via
  valuesFrom), bootstrap `deploy-key` (applied by `just seed` via `sops -d`).
- Rotation: age key done, flux deploy key done (GitHub-side add pending),
  netbird owner password done. Pending dashboard rotation: NetBird setup
  key, CF tunnel token → then update the sops secrets +
  `ansible/bootstrap.yml` + `talos/{netbird,cloudflared}-extension.sops.yaml`.
- Future: ESO + Vaultwarden (vault.hereti.cc) via
  `Ponchia/vaultwarden-eso-provider` (webhook) or a `bw serve` sidecar;
  ESO 2.7's `bitwarden` provider targets Bitwarden Secrets Manager.

## Housekeeping
- This file is committed as of 2026-12-16.
- Cluster access: `generated/kubeconfig` (single context) or `talosctl` with
  `generated/talosconfig`.
- `manifests/`, `kustomize/` (test trees), and 3 helm-values files are
  deliberately gitignored.
