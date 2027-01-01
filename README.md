# DevOps Intern Final Assessment — NGINX + Docker + GitHub Actions + Nomad + Loki

A small, reproducible deployment pipeline for a static NGINX page. The page embeds the candidate name, assessment date, and a build identifier at **image build time**.

> Candidate: Akhil Buddhi · Assessment date: 2026-10-29

## Architecture

1. GitHub stores the source and Nomad job.
2. GitHub Actions validates files, builds the image, smoke-tests the rendered page, and publishes the image to GitHub Container Registry (GHCR).
3. Nomad schedules the published image using the Docker task driver.
4. Nomad captures task stdout/stderr. For centralized logs, the included Fluent Bit + Loki + Grafana stack is provided. See **Logging integration note** below.

## Repository layout

```text
.
├── .github/workflows/ci.yml
├── .gitignore
├── Dockerfile
├── index.html
├── logging/
│   ├── docker-compose.yml
│   ├── fluent-bit.conf
│   └── parsers.conf
├── nomad/nginx.nomad.hcl
└── README.md
```

## Prerequisites

- Git and Docker
- A GitHub repository where GitHub Actions is enabled
- HashiCorp Nomad with a client node using the Docker task driver
- For local deployment: a Nomad dev agent and Docker running on the same machine
- Optional centralized logging stack: Docker Compose

## 1. Build and test locally

Run from the repository root:

```bash
docker build \
  --build-arg BUILD_ID="$(git rev-parse --short HEAD 2>/dev/null || echo local)" \
  --build-arg ASSESSMENT_DATE=2026-10-29 \
  --build-arg "DISPLAY_NAME=Akhil Buddhi" \
  -t nginx-assessment:local .

docker run --rm -d --name nginx-assessment -p 8080:80 nginx-assessment:local
curl --fail http://localhost:8080/
docker logs nginx-assessment
docker stop nginx-assessment
```

Expected page values: `Akhil Buddhi`, `2026-10-29`, and the selected build identifier.

## 2. Push to GitHub and run CI

Create an empty repository on GitHub, then:

```bash
git init
git add .
git commit -m "Add NGINX DevOps assessment pipeline"
git branch -M main
git remote add origin https://github.com/YOUR_GITHUB_USERNAME/YOUR_REPOSITORY.git
git push -u origin main
```

Replace the URL with your repository URL. The workflow at `.github/workflows/ci.yml` runs on pushes and pull requests. Pull requests run validation/build/smoke tests; pushes to branches other than PRs publish an image to GHCR.

The workflow uses the repository's automatically provided `GITHUB_TOKEN`; no personal access token is required for CI publishing. In repository **Settings → Actions → General**, ensure workflow permissions permit reading repository contents and writing packages.

After a successful push, find the package under your GitHub profile's **Packages**. For the simplest assessment deployment, make the package public so Nomad can pull it without registry credentials. Do not commit registry passwords or access tokens.

## 3. Validate and deploy with Nomad

First ensure the Nomad agent is running and `nomad status` can reach it. For a local-only learning environment, start a dev agent in a separate terminal:

```bash
nomad agent -dev
```

In another terminal, validate the job:

```bash
nomad job validate nomad/nginx.nomad.hcl
```

For a local image test, the default image is `nginx:1.28-alpine`. For the CI image, pass the GHCR image with a full immutable commit tag:

```bash
nomad job plan -var="image=ghcr.io/YOUR_GITHUB_USERNAME/YOUR_REPOSITORY:YOUR_COMMIT_SHA" nomad/nginx.nomad.hcl
nomad job run -var="image=ghcr.io/YOUR_GITHUB_USERNAME/YOUR_REPOSITORY:YOUR_COMMIT_SHA" nomad/nginx.nomad.hcl
```

Use the lowercase image path shown by GHCR. `YOUR_COMMIT_SHA` must be the commit SHA tag published by the workflow (full SHA, not `latest`). For a private package, configure registry credentials securely on the Nomad client or in the job using the documented Nomad Docker-driver authentication configuration.

Inspect the deployment:

```bash
nomad job status nginx-assessment
nomad alloc status <ALLOCATION_ID>
nomad alloc logs <ALLOCATION_ID> nginx
curl --fail http://localhost:8080/
```

The job reserves host port `8080` and maps it to container port `80`. Port `8080` must be free on the Nomad client. A dev agent is for demonstration only, not production.

## 4. Centralized logging with Loki and Grafana

Start the observability services:

```bash
cd logging
docker compose up -d
```

- Grafana: http://localhost:3000
- Local-only Grafana credentials: `admin` / `change-me-local-only`
- Loki API: http://localhost:3100
- Fluent Bit Forward input: `localhost:24224`

In Grafana, add a Loki data source with URL `http://loki:3100` (the Grafana container reaches Loki over the Compose network). Use **Explore** to query `{job="nomad-nginx"}` after logs have been forwarded.

The Nomad job configures Docker's `fluentd` logging driver to forward container stdout/stderr to Fluent Bit at `127.0.0.1:24224`. For this local setup, run the Compose logging stack on the **same host as the Docker daemon used by the Nomad client**. If Nomad runs on another machine, change `fluentd-address` to that machine's reachable Fluent Bit endpoint and adjust the Compose port binding/firewall accordingly. The Fluent Bit Forward input then sends records to Loki. Verify actual ingestion in Grafana before claiming success; `nomad alloc logs <ALLOCATION_ID> nginx` remains useful for local troubleshooting.

## 5. Evidence to include in your submission

Capture screenshots or paste sanitized output for:

- GitHub repository files and `.gitignore`
- A successful GitHub Actions run
- The published GHCR image and commit-SHA tag
- `nomad job validate` and `nomad job status`
- The live page showing your name, date, and build ID
- Grafana Explore showing logs received by Loki

## Design choices

- **Immutable image tag:** CI publishes the full Git commit SHA so deployment points to a reproducible version.
- **Build-time metadata:** Docker build arguments are substituted into the static HTML during the image build; they are not runtime environment variables.
- **Health check:** Nomad checks HTTP `/` and can use the check status for service health.
- **No Kubernetes YAML:** the deployment definition is written as a Nomad HCL job.
- **No secrets in Git:** CI uses the built-in GitHub Actions token, and local secrets are excluded by `.gitignore`.

## Troubleshooting

- **GHCR pull denied:** ensure the package is public, or configure registry authentication on the Nomad client.
- **Port 8080 busy:** change `static = 8080` in the Nomad job and update the curl command.
- **Nomad task pending:** check `nomad alloc status <ALLOCATION_ID>`, Docker availability, client eligibility, and resource capacity.
- **Page shows placeholders:** ensure Docker build ran with all three build arguments and rebuild the image.
- **No logs in Loki:** check Fluent Bit health, whether the Nomad Docker daemon can reach `127.0.0.1:24224`, the Docker `fluentd` logging driver, and Grafana's Loki data source. The Compose stack and Nomad client must use the same host for the default address.
- **CI does not publish:** pull requests intentionally do not publish; inspect the Actions log and repository package permissions.

## References

- Nomad job specification: https://developer.hashicorp.com/nomad/docs/job-specification
- Nomad Docker task driver: https://developer.hashicorp.com/nomad/docs/job-declare/task-driver/docker
- Create and submit a Nomad job: https://developer.hashicorp.com/nomad/docs/job-declare/create-job
- GitHub Actions documentation: https://docs.github.com/actions
- Loki documentation: https://grafana.com/docs/loki/latest/
- Fluent Bit documentation: https://docs.fluentbit.io/manual/
