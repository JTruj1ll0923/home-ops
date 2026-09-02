# Pangolin + Traefik — Clean Kustomize Plan

## Current state (to be wiped)
- `pangolin` ns — kustomize-applied, `controller` mode, manual patches on Traefik
- `traefik` ns — helm-installed, 6 revisions, PVC patched by hand
- `pangolin-test` ns — sandbox, done
- `192.168.0.31` — Traefik LB IP

---

## Phase 0: Tear down (5 min)
1. `helm uninstall traefik -n traefik`
2. `kubectl delete ns traefik pangolin pangolin-test --cascade=foreground`
3. Delete PVCs: `traefik-acme`, `pangolin-gerbil-config`
4. Delete `192.168.0.31` MetalLB assignment (auto-released on svc delete)

---

## Phase 1: Traefik via kustomize (10 min)
**Structure:** `~/home-ops/talos-cluster/kustomize/traefik/`
```
base/
  manifests.yaml          ← helm template output
  kustomization.yaml
overlays/default/
  kustomization.yaml
  pvc.yaml                ← traefik-acme PVC (local-path, 1Gi)
```

**Traefik values** (`helm template` inputs):
- `service.type: LoadBalancer`, `loadBalancerIP: 192.168.0.31`
- `certificatesResolvers.letsencrypt.acme.email: justin@hereti.cc`
- `certificatesResolvers.letsencrypt.acme.storage: /data/acme.json`
- `certificatesResolvers.letsencrypt.acme.dnsChallenge.provider: cloudflare`
- `certificatesResolvers.letsencrypt.acme.dnsChallenge.resolvers: [1.1.1.1:53, 8.8.8.8:53]`
- `additionalArguments: [--serversTransport.insecureSkipVerify=true]`
- `envFrom: [{secretRef: {name: cloudflare-dns-token}}]`
- `volumes: [{name: data, mountPath: /data, type: pvc, persistentVolumeClaim: {claimName: traefik-acme}}]`

**Overlay adds:**
- PVC `traefik-acme` (local-path, RWO, 1Gi)
- Secret `cloudflare-dns-token` with `CF_DNS_API_TOKEN`

**Apply:** `kubectl apply -k overlays/default`

---

## Phase 2: Pangolin via kustomize (10 min)
**Structure:** `~/home-ops/talos-cluster/kustomize/pangolin/`
```
base/
  manifests.yaml          ← helm template output
  kustomization.yaml
overlays/default/
  kustomization.yaml
```

**Pangolin values:**
- `deployment.type: controller`, `mode: multi`
- `database.mode: embedded`, embedded auth password
- `pangolin.config.app.dashboard_url: https://pangolin.hereti.cc`
- `pangolin.config.domains.domain1.base_domain: hereti.cc`, `cert_resolver: letsencrypt`
- `pangolin.config.gerbil.base_endpoint: pangolin.hereti.cc`
- `pangolin.config.traefik.enabled: true`, `prefer_wildcard_cert: true`
- `pangolin.ingressRoute.dashboard.enabled: true`, `host: pangolin.hereti.cc`, `entryPoints: [websecure]`, `tls.certResolver: letsencrypt`
- `traefik.enabled: false`

**Apply:** `kubectl apply -k overlays/default`

---

## Phase 3: Verify (5 min)
1. Traefik pod healthy at `192.168.0.31`
2. ACME DNS-01 issues cert for `*.hereti.cc`
3. `https://pangolin.hereti.cc` → dashboard login
4. Setup token: `kqsxaz1nx74dhyjldowqsxv4dkpya5or`
5. Complete initial setup in UI

---

## Phase 4: pangolin-ingress-controller (future)
After dashboard is live:
1. Create API key in Pangolin
2. Deploy `corelyr-oss/pangolin-ingress-controller` (GHCR image)
3. Point at `http://pangolin.pangolin.svc.cluster.local:3000`
4. Test with sample Ingress

---

## Artifacts to save
- `~/home-ops/talos-cluster/kustomize/traefik/`
- `~/home-ops/talos-cluster/kustomize/pangolin/`
- `~/home-ops/talos-cluster/helm-values/traefik-values.yaml`
- `~/home-ops/talos-cluster/helm-values/pangolin-values.yaml`