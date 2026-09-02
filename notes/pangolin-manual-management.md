# Pangolin Dashboard — Manual Resource Management

## Overview

Instead of the `pangolin-ingress-controller` (which is designed for the SaaS API), you manage **Resources** and **Targets** directly in the Pangolin dashboard. Pangolin acts as your reverse proxy — traffic flows:

```
Client → Cloudflare/DNS → 192.168.0.31 (Traefik) → Pangolin → Backend Service
```

---

## Prerequisites

- **Pangolin dashboard**: `https://pangolin.hereti.cc`
- **Organization**: `heretic-collective`
- **Site**: `hairy-glossy-snake`
- **Domain**: `hereti.cc` (already configured with `cert_resolver: letsencrypt`)

---

## Step 1: Add a Target

A **Target** is the backend service Pangolin proxies to.

1. Navigate to **Organization → Targets**
2. Click **Add Target**
3. Fill in:
   - **Name**: descriptive (e.g., `grafana-monitoring`)
   - **IP**: the Kubernetes ClusterIP or node-port IP (e.g., `10.108.38.168`)
   - **Port**: the service port (e.g., `80`)
   - **Protocol**: `TCP`
   - **Site**: select `hairy-glossy-snake`
4. Click **Save**

> **Finding the IP**: `kubectl get svc <name> -n <namespace> -o jsonpath='{.spec.clusterIP}'`

---

## Step 2: Create a Resource

A **Resource** is the public-facing endpoint (domain + path) that maps to a Target.

1. Navigate to **Organization → Resources**
2. Click **Add Resource**
3. Fill in:
   - **Name**: descriptive (e.g., `grafana`)
   - **Domain**: `grafana.hereti.cc` (must be under your registered `hereti.cc` domain)
   - **Type**: `HTTP` or `TCP` depending on your service
   - **Target**: select the target you created in Step 1
   - **Path**: `/` (or specific path like `/api`)
   - **TLS**: enable (uses your Let's Encrypt cert)
   - **Access Control**: configure roles/users if needed
4. Click **Save**

---

## Step 3: Verify

1. Check **Resources** list — status should show as active
2. Visit `https://<your-domain>.hereti.cc` in a browser
3. If using Cloudflare, ensure the DNS record points to your origin (`192.168.0.31`)

---

## Common Scenarios

### HTTP Service (e.g., Grafana, Nextcloud)
- **Target**: ClusterIP + port
- **Resource**: HTTP type, domain, TLS enabled
- **Example**: `grafana.hereti.cc` → `10.108.38.168:80`

### TCP Service (e.g., SSH, Database)
- **Target**: ClusterIP + port
- **Resource**: TCP type, specify port range
- **Example**: `ssh.hereti.cc:22` → `10.96.0.10:22`

### Multiple Paths on Same Domain
- Create separate resources with different paths
- **Example**: 
  - `app.hereti.cc/api` → backend API
  - `app.hereti.cc/` → frontend

---

## Updating a Target

If a Kubernetes service IP changes (rare for ClusterIP, common for NodePort):

1. **Targets → Edit** → update IP/port → **Save**
2. No need to recreate the Resource — it references the Target by ID

---

## Removing a Resource

1. **Resources → Edit** → **Delete**
2. Optionally delete the associated Target afterward
3. DNS record (if any) should be cleaned up

---

## Troubleshooting

| Symptom | Check |
|---|---|
| 404 from dashboard | Verify domain is registered under `hereti.cc` in Organization → Domains |
| Connection refused | Verify Target IP/port is reachable from Pangolin pod |
| TLS errors | Ensure cert resolver is `letsencrypt` and domain propagation completed |
| Route not appearing | Verify Site is active and healthy in **Sites** |

---

## Quick Reference

| Concept | Description |
|---|---|
| **Organization** | Top-level container (`heretic-collective`) |
| **Site** | Network connection point (`hairy-glossy-snake`) |
| **Domain** | Registered domain (`hereti.cc`) |
| **Target** | Backend endpoint (IP + port) |
| **Resource** | Public endpoint (domain → target mapping) |