# Excaliself on UDS Core

Self-hosted [Excaliself](https://excaliself.com) (Excalidraw for teams) packaged for
[UDS Core](https://uds.defenseunicorns.com): a Helm chart, a Zarf package, and a UDS bundle.
This repo follows the upstream Docker Compose deployment
(https://excaliself.com/docs/docker-compose/) — same app image and environment variables,
plus bundled PostgreSQL and native OIDC SSO via UDS Core/Keycloak.

## What's in here

| Path | Purpose |
|---|---|
| `chart/` | Helm chart: Deployment + Service, bundled PostgreSQL StatefulSet, secrets, and the UDS `Package` CR (`templates/uds-package.yaml`) |
| `zarf.yaml` | Zarf package definition (images pinned by digest, deploy-time variables) |
| `values/common-values.yaml` | Injects Zarf variables (`DOMAIN`, secrets, SSO domains) into the chart |
| `bundle/uds-bundle.yaml` | UDS bundle composing the package (published artifact) |
| `bundle/uds-config.example.yaml` | Example deploy-time variables — copy to `bundle/uds-config.yaml` |
| `tasks.yaml` | Local dev tasks: `uds run create-package`, `create-bundle`, `deploy`, `publish` |
| `.github/workflows/` | CI validation + tag-triggered OCI publishing |

## Architecture notes

- **One replica only.** Excaliself keeps live collaboration rooms in process memory, so the
  app Deployment is pinned to `replicas: 1` with a `Recreate` strategy. Do not scale it.
- **PostgreSQL** runs in-chart as a single-instance StatefulSet using
  `ghcr.io/tylerobara/containers/bitnami-postgres:18.7` (digest-pinned) with a PVC on the
  cluster's default StorageClass. Set `postgres.enabled=false` plus
  `existingDatabaseSecret` (a Secret containing `DATABASE_URL`) for an external database.
- **App image** is pinned: `ghcr.io/maciekzygmunt/excaliself:0.15.2@sha256:f199a03c…`.
  To upgrade, bump the tag+digest in `chart/values.yaml` and `zarf.yaml`, and `appVersion`
  in `chart/Chart.yaml`. The app runs its own DB migrations on startup.
- **Ingress** is the UDS tenant gateway: `https://excaliself.<DOMAIN>`
  (default `https://excaliself.uds.dev`). UDS uptime checks hit `/api/health`.

## SSO (native OIDC via UDS manifests)

The UDS `Package` CR declares an `openid-connect` SSO client (`uds-excaliself`). The UDS
Operator registers it in Keycloak and generates an `excaliself-sso` Secret that the app
consumes via `OIDC_ISSUER` / `OIDC_CLIENT_ID` / `OIDC_CLIENT_SECRET` / `OIDC_NAME` — no
hand-created Keycloak client or secrets needed. Details:

- Issuer: `https://sso.<DOMAIN>/realms/uds`
- Redirect URI: `https://excaliself.<DOMAIN>/api/auth/callback/oidc`
  (Excaliself only supports SSO callbacks at its `BASE_URL`)
- `SSO_ALLOWED_DOMAINS` (default `uds.dev`): email domains that auto-join on first SSO
  sign-in. Keycloak users created with the UDS task runner
  (`uds run common-setup:keycloak-user`) get `@uds.dev` emails and must have
  `email_verified: true` — the task runner sets that.
- Email/password sign-in and invites keep working alongside the SSO button.

## Configuration

Deploy-time variables (Zarf variables, see `zarf.yaml`):

| Variable | Default | Description |
|---|---|---|
| `DOMAIN` | `uds.dev` | Public domain suffix |
| `BETTER_AUTH_SECRET` | — (required) | `openssl rand -base64 32` |
| `POSTGRES_PASSWORD` | — (required) | Hex only, it is embedded in `DATABASE_URL`: `openssl rand -hex 24` |
| `SSO_ALLOWED_DOMAINS` | `uds.dev` | Comma-separated email domains allowed to auto-join via SSO |

## Build and deploy locally

Prereqs: UDS CLI (`uds`), Helm, and a running UDS Core cluster as your kubeconfig context.

```bash
# 1. Provide secrets
cp bundle/uds-config.example.yaml bundle/uds-config.yaml
#    edit BETTER_AUTH_SECRET / POSTGRES_PASSWORD in bundle/uds-config.yaml

# 2. Build package + bundle and deploy
uds run deploy
#    (equivalently: uds zarf package create --confirm --skip-sbom &&
#	uds create bundle --confirm &&
#	UDS_CONFIG=bundle/uds-config.yaml uds deploy uds-bundle-*.tar.zst --confirm)

# 3. Verify
kubectl get package -n excaliself        # expect Ready, SSO client uds-excaliself
curl -sI https://excaliself.uds.dev      # app login page
```

Standalone Helm (non-Zarf, still needs a UDS Core cluster for the `Package` CR):

```bash
helm install excaliself oci://ghcr.io/tylerobara/excaliself-uds/helm/excaliself \
  --namespace excaliself --create-namespace \
  --set secrets.betterAuthSecret=... --set secrets.postgresPassword=...
```

## Publishing (CI)

Pushing a `vX.Y.Z` tag runs `.github/workflows/release.yaml`, which stamps the version
into the chart/Zarf/bundle metadata and publishes OCI artifacts to GHCR:

- Helm chart: `oci://ghcr.io/tylerobara/excaliself-uds/helm/excaliself:<version>`
- Zarf package (per architecture): `oci://ghcr.io/tylerobara/uds/excaliself:<version>-<arch>`
  (e.g. `0.1.0-amd64`, `0.1.0-arm64`)
- UDS bundle (per architecture): `oci://ghcr.io/tylerobara/uds/bundles/excaliself:<version>-<arch>`

Deploy the published bundle matching your cluster architecture:

```bash
uds deploy oci://ghcr.io/tylerobara/uds/bundles/excaliself:0.1.0-amd64 \
  --set BETTER_AUTH_SECRET=... --set POSTGRES_PASSWORD=...
```

PRs run `.github/workflows/ci.yaml`: Helm lint/template smoke test, Zarf package build,
and bundle build + inspect validation.

## Dependency updates

- **GitHub Actions** — Dependabot (`.github/dependabot.yml`) opens weekly PRs; minor/patch
  updates are grouped into one PR.
- **Container images** — Renovate (`renovate.json`, requires the Renovate GitHub App)
  tracks `ghcr.io/maciekzygmunt/excaliself` and
  `ghcr.io/tylerobara/containers/bitnami-postgres` via regex managers that bump the
  version **and digest** in sync across `chart/values.yaml`, `chart/Chart.yaml`
  (`appVersion`), and `zarf.yaml`. Dependabot's Docker ecosystem can't do this — it only
  reads Dockerfiles/Compose files, not Helm values or Zarf definitions — which is why
  Renovate handles images. Review image PRs before merging: app upgrades run DB
  migrations, so test on a dev cluster first.

## References

- Excaliself docs: https://excaliself.com/docs/docker-compose/ (deployment),
  https://excaliself.com/docs/environment/ (env vars),
  https://excaliself.com/docs/single-sign-on/ (SSO behavior)
- UDS packaging guide: https://uds.defenseunicorns.com/core/main/how-to-guides/packaging-applications/create-uds-package/
