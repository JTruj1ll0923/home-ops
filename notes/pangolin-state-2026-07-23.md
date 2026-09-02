# Pangolin Namespace State — 2026-07-23

## Current Architecture Attempt: bundled_traefik sidecar

### Helm Release
- Chart: `/home/justin/pangolin-0.1.0-alpha.0.tgz` (pangolin-0.1.0-alpha.0)
- Values: `~/home-ops/talos-cluster/helm-values/pangolin-values.yaml`
- Release: `pangolin` in `pangolin` namespace

### Values Summary
- `deployment.type: standalone`, `deployment.mode: multi`
- `database.mode: embedded`, Postgres password: `fdd852a98fcb87369407f765ee028a5fc9007293c4eb39b9b3a0cb79c784efb1`
- `pangolin.config.traefik.enabled: false` (disabled to avoid duplicate YAML key)
- `extraConfig` provides sole `traefik:` block:
  ```yaml
  traefik:
    enabled: true
    http_entrypoint: web
    https_entrypoint: websecure
    cert_resolver: letsencrypt
    prefer_wildcard_cert: false
    additional_middlewares: []
    mode: bundled_traefik
    file_mode: true
    disable_kubernetes_controller: true
  ```
- `traefik.enabled: true` (creates separate traefik deployment, but we're using sidecar instead)
- `traefik.persistence.enabled: true`
- `traefik.config.*` — standard ACME/dashboard/probe settings

### Manual Patches (NOT in Helm values — lost on upgrade)
- Added `traefik` sidecar container to `deploy/pangolin`:
  - Image: `traefik:v3.4`
  - Args:
    ```
    --global.checkNewVersion
    --entrypoints.web.address=:80
    --entrypoints.websecure.address=:443
    --providers.file.directory=/var/dynamic/
    --providers.file.watch=true
    --api.dashboard=true
    --api.insecure=true
    --certificatesresolvers.letsencrypt.acme.httpchallenge.entrypoint=web
    --certificatesresolvers.letsencrypt.acme.storage=/data/acme.json
    ```
  - Ports: 80, 443, 8080
  - VolumeMounts: `dynamic-config` → `/var/dynamic/`, `traefik-data` → `/data/`
- Added volumes: `dynamic-config` (emptyDir), `traefik-data` (emptyDir)
- Mounted `dynamic-config` in pangolin container at `/var/dynamic`

### Service
- `pangolin-traefik` LoadBalancer at `192.168.0.31`
- Selector: `app.kubernetes.io/component: pangolin` (patched from `traefik-standalone`)
- Ports: 80→80, 443→443

### Pods
- `pangolin-758dfcdcb6-*` — 2/2 (pangolin + traefik sidecar)
- `pangolin-embedded-postgres-*` — 1/1
- Old `pangolin-traefik` deployment deleted (redundant with sidecar)

### Issues
- `router_config.yml` is `{}` (empty) — no sites/resources created yet
- Port 80 returns 404 — no routes configured yet (expected)
- Dashboard access not tested yet

### PVCs
- `pangolin-gerbil-config` — Pending (1Gi, local-path)
- `pangolin-traefik-acme` — deleted (was causing old traefik pod to hang)

### Setup Token
`no0efw5pv7msdqzcloufnp77it44cyyd`

### Next Step
Evaluate `corelyr-oss/pangolin-ingress-controller` as alternative to bundled_traefik sidecar pattern.