# Community Payback maintenance page

A maintenance page for the Community Payback UIs on the Cloud Platform. We switch a UI's traffic to it during planned downtime, an incident, or when taking the service offline. Users then see a page saying the service is unavailable, instead of an error.

| UI | Production URL |
| --- | --- |
| Manage community payback | https://community-payback.hmpps.service.justice.gov.uk |
| Supervisors | https://community-payback-supervisors.hmpps.service.justice.gov.uk |

**To deploy the page, or turn maintenance on or off, follow the [CP Runbook - Maintenance page](https://dsdmoj.atlassian.net/wiki/spaces/CP1/pages/6391202115/CP+Runbook+-+Maintenance+page) in Confluence.**

This repo is a fork of Cloud Platform's [cloud-platform-maintenance-page](https://github.com/ministryofjustice/cloud-platform-maintenance-page), following the [maintenance page guide](https://user-guide.cloud-platform.service.justice.gov.uk/documentation/other-topics/maintenance-page.html).

## How it works

- `index.html` is a self-contained page: styles, font and logo are all inline, because the app is down. nginx (`bitnami/nginx`) serves it for every path.
- `index.html` is also a template. At container start-up, `render-page.sh` fills in the return time and support contact from environment variables, writes the final page, then starts nginx as normal (see [Return time and support contact](#return-time-and-support-contact)).
- The page is kept running in each `hmpps-community-payback-<env>` namespace, as deployment `maintenance-page` and service `maintenance-page-svc` (port 80). Both UIs share the namespace, so one deployment serves both.
- On its own, the page receives no traffic. To turn maintenance on for a UI, point that UI's ingress backend at `maintenance-page-svc`. To turn it off, point it back at the app. Each UI is switched independently, with no downtime.

## What's in this repo

| Path | Purpose |
| --- | --- |
| `index.html` | The page (a template, filled in at start-up) |
| `render-page.sh` | Start-up script that renders the page from environment variables, then starts nginx |
| `Dockerfile` | nginx image serving the page, with `render-page.sh` as its entrypoint |
| `conf/maintenance_page.conf` | nginx config |
| `kubectl_deploy/` | Deployment and service, applied with `kubectl` |
| `.github/workflows/docker-build.yaml` | **Publish docker images**: builds the image and pushes it to ECR (manual, or on release) |
| `.github/workflows/test-image.yaml` | Builds and checks the image on pull requests |

## Return time and support contact

These are set as environment variables on the deployment, so they change without a rebuild:

| Variable | Effect |
| --- | --- |
| `RETURN_DATE` (`YYYY-MM-DD`) and `RETURN_TIME` (e.g. `9am`) | Shows "You can use it from 9am on Monday 7 December 2026." The weekday is worked out from the date. Anything that isn't a real `YYYY-MM-DD` date is logged as a warning, and the page says "Try again later." |
| `SUPPORT_EMAIL` | Read from the `hmpps-community-payback-support-emails` secret (key `SUPPORT_EMAIL_ADDRESS`), so the address isn't committed to this public repo. Adds a "contact the support team" line. Optional: if it's missing, the line is left out. |

- With nothing set, the page says "Try again later."
- Values are HTML-escaped before going into the page.
- The return time is shared by both UIs, and isn't cleared when maintenance is turned off.

To set, clear or check the return time, see the [runbook](https://dsdmoj.atlassian.net/wiki/spaces/CP1/pages/6391202115/CP+Runbook+-+Maintenance+page).

## Changing the page

1. Edit `index.html` and open a pull request. `test-image.yaml` builds the image.
2. After merging, go to Actions → **Publish docker images** → **Run workflow** on `main`. It pushes the image to ECR, tagged with the commit SHA and `latest`.
3. Update each environment: see "Steps: Deploy or update the maintenance page" in the [runbook](https://dsdmoj.atlassian.net/wiki/spaces/CP1/pages/6391202115/CP+Runbook+-+Maintenance+page#Steps%3A-Deploy-or-update-the-maintenance-page).

To check the page locally:

```bash
docker build -t maintenance-page .
docker run --rm -p 8080:8080 \
  -e RETURN_DATE=2026-12-07 -e RETURN_TIME=9am -e SUPPORT_EMAIL=team@example.com \
  maintenance-page
# open http://localhost:8080 (leave out the -e options to see the defaults)
```

Re-run **Publish docker images** from time to time, then update each environment, to pick up updates to the `bitnami/nginx:latest` base image.

## Image registry

- ECR repository: `754256621582.dkr.ecr.eu-west-2.amazonaws.com/hmpps-community-payback-devs/hmpps-community-payback-maintenance`
- It's defined in [cloud-platform-environments](https://github.com/ministryofjustice/cloud-platform-environments) at `namespaces/live.cloud-platform.service.justice.gov.uk/hmpps-community-payback-dev/resources/ecr.tf` (added in cloud-platform-environments#48966).
- That module creates this repo's `ECR_ROLE_TO_ASSUME` and `ECR_REGISTRY_URL` secrets, and its `ECR_REGION` and `ECR_REPOSITORY` variables. The workflow logs in to AWS with GitHub OIDC, so no AWS keys are stored.
