# Application Maintenance Page

## Community Payback

A fork of [cloud-platform-maintenance-page](https://github.com/ministryofjustice/cloud-platform-maintenance-page) for the Community Payback UIs. It is kept close to upstream. Our changes:

- The title, header and message in `index.html`. `index.html` is a template: at startup `render-page.sh` fills in the return time and support contact from environment variables, then starts nginx as normal:
  - `RETURN_DATE` (`YYYY-MM-DD`) and `RETURN_TIME` (e.g. `9am`) show "You can use it from 9am on Monday 7 December 2026." The day of the week is worked out from the date. With no `RETURN_DATE`, or an invalid one, the page says "Try again later."
  - `SUPPORT_EMAIL` comes from the `hmpps-community-payback-support-emails` secret, so it is not written into this public repo. If it is missing, the help line is left out.

  Set the return time with `kubectl -n hmpps-community-payback-<env> set env deployment/maintenance-page RETURN_DATE=2026-12-07 RETURN_TIME=9am`, which restarts the pod with the new message. Clear it with `RETURN_DATE- RETURN_TIME-`.
- The image is published to ECR (`hmpps-community-payback-devs/hmpps-community-payback-maintenance`) by `.github/workflows/docker-build.yaml`, which is upstream's `docker-build-ecr-example.yaml` (the DockerHub workflow it replaces only applies to Cloud Platform's own image). It runs when a GitHub release is published, or manually, and tags the image with the git SHA and `latest`. The deployment uses `latest`, so after a new image is pushed run `kubectl -n hmpps-community-payback-<env> rollout restart deployment/maintenance-page`. The ECR repository and the `ECR_ROLE_TO_ASSUME` / `ECR_REGION` / `ECR_REPOSITORY` GitHub settings come from the `ecr.tf` module in `cloud-platform-environments` (`hmpps-community-payback-dev` namespace).
- `kubectl_deploy/maintenance-deploy.yaml` uses that image, sets the environment variables above and sets the security context that the `restricted` pod security standard in our namespaces requires.

Deploy into a namespace (both UIs share `hmpps-community-payback-<env>`):

```bash
kubectl -n hmpps-community-payback-<env> apply -f kubectl_deploy/
kubectl -n hmpps-community-payback-<env> rollout status deployment/maintenance-page
```

Switch a UI on and off by editing its ingress (`hmpps-community-payback-ui-v1-2` or `hmpps-community-payback-supervisors-ui-v1-2`) and setting each `backend.service.name` to `maintenance-page-svc`, or back to the app's service. Both use port 80. Note that the next Helm deploy of the UI puts the ingress back to the app.


## Overview
This directory contains the manifest files needed to deploy a standard maintenance page into your namespace.

This directory also contains the maintenance page HTML file, along with a DockerFile to compile an image.

The HTML provided by default is a basic MoJ-branded page. This can be customised for your own needs.

## Deploying the page

Fork and rename this repo into your own account/team.

Update the html with your content.

Update your associated application ECR module to include your newly forked maintenance page repo in the `github_repositories` list https://github.com/ministryofjustice/cloud-platform-terraform-ecr-credentials/blob/main/examples/ecr.tf#L15.

Configure the Github actions to build the maintenance page image to your ECR.

You can then deploy the service and deployment as part of your application.

## Redirecting traffic 

Having deployed the maintenance page is not enough - traffic must be redirected to it.

This can be achieved by changing the `serviceName` field in your current ingress to point to `maintenance-page-svc`.  
This can either be done by redeploying the ingress or doing an in-place edit of the ingress.

## Cleaning up 

Once the maintenance page is not needed anymore:

- Change the `serviceName` in your ingress back to the original value (pointing to your app)
- Make sure the your app can be reached via the URL, as expected.
- Remove your container from ECR
- Remove your fork of this repository.