# Maintenance page runbook

Use this runbook to deploy the Community Payback maintenance page, and to show it to users instead of a UI. Use it for planned downtime, for an incident, or when taking the service offline in containment.

- Planned downtime must be outside 9am to 5pm, Monday to Friday (see the SLO).
- Maintenance time counts towards uptime (see the SLO).
- Related: _[SLO]_ · _[Incident process]_ · _[CP Runbook – Take the service offline and bring it back]_

## Quick reference

| UI | Ingress | App service |
| --- | --- | --- |
| Manage community payback (`community-payback[-env].hmpps.service.justice.gov.uk`) | `hmpps-community-payback-ui-v1-2` | `hmpps-community-payback-ui` |
| Supervisors (`community-payback-supervisors[-env].hmpps.service.justice.gov.uk`) | `hmpps-community-payback-supervisors-ui-v1-2` | `hmpps-community-payback-supervisors-ui` |

- Namespace: `hmpps-community-payback-<env>`, where `<env>` is `dev`, `test`, `preprod` or `prod`.
- Maintenance service: `maintenance-page-svc`, port `80`. The UI services also use port `80`.

Each UI is switched on its own. Switching one has no effect on the other.

## Before you start

- **Access:**
  - dev and test: the `hmpps-community-payback-devs` GitHub team.
  - preprod and prod: the `hmpps-community-payback-live` GitHub team.
- **Tell people:** say in the team channel which UI and which environment you're switching, and why.
- **Pause UI deployments.** A Helm deploy of a UI resets its ingress, which turns maintenance off without warning. Don't deploy that UI to the environment until maintenance is off:
  - **dev** is deployed automatically on every merge to `main`. Disable the pipeline, and re-enable it afterwards:
    ```bash
    gh workflow disable pipeline.yml -R ministryofjustice/hmpps-community-payback-<ui|supervisors-ui>
    ```
  - **test, preprod and prod** are only deployed manually, through "Deploy branch to environment" (and "Deploy to environment" in the supervisors UI). Tell the team not to run them against that environment.

In the commands below, set these for the UI and environment you're working on:

```bash
NS=hmpps-community-payback-<env>
INGRESS=hmpps-community-payback-<ui|supervisors-ui>-v1-2
APP_SVC=hmpps-community-payback-<ui|supervisors-ui>
```

Check all three are filled in. Variables only last for the current terminal, so set them again in any new one:

```bash
echo "NS=$NS INGRESS=$INGRESS APP_SVC=$APP_SVC"
```

If a command fails with `resource(s) were provided, but no name was specified`, one of these is empty.

## 1. Check the maintenance page is running

```bash
kubectl -n $NS get deployment maintenance-page
kubectl -n $NS get endpoints maintenance-page-svc
```

The deployment should show `1/1` ready, and the endpoints should list an IP. If the deployment doesn't exist, follow [Deploy or update the maintenance page](#deploy-or-update-the-maintenance-page) first.

## 2. Turn maintenance ON

### Set the return time (optional)

If you know when the service will be back, set it before switching, so users never see the wrong message. The date must be `YYYY-MM-DD`. The day of the week is worked out for you.

```bash
kubectl -n $NS set env deployment/maintenance-page RETURN_DATE=2026-12-07 RETURN_TIME=9am
kubectl -n $NS rollout status deployment/maintenance-page
kubectl -n $NS logs deployment/maintenance-page | grep -E 'Maintenance page:|WARNING'
```

The log should say `Maintenance page: You can use it from 9am on Monday 7 December 2026.` If it shows a `WARNING`, the date wasn't valid and the page says "Try again later." instead.

Without a return time, the page says "Try again later." Check it isn't showing a date left over from earlier maintenance:

```bash
kubectl -n $NS logs deployment/maintenance-page | grep 'Maintenance page:'
```

If it shows an old date, clear it (see step 4).

The return time is shared by both UIs: there's one maintenance page per namespace. If the other UI is also in maintenance, it shows the same message.

### Switch the ingress

Point both ingress paths (`/` and `/health`) at the maintenance page:

```bash
kubectl -n $NS patch ingress $INGRESS --type=json -p '[
  {"op":"replace","path":"/spec/rules/0/http/paths/0/backend/service/name","value":"maintenance-page-svc"},
  {"op":"replace","path":"/spec/rules/0/http/paths/1/backend/service/name","value":"maintenance-page-svc"}
]'
```

Or edit the ingress interactively with `kubectl -n $NS edit ingress $INGRESS`, and change both `backend.service.name` values to `maintenance-page-svc`. Leave the port at `80`.

Check it:

```bash
kubectl -n $NS get ingress $INGRESS \
  -o jsonpath='{range .spec.rules[*].http.paths[*]}{.path} -> {.backend.service.name}{"\n"}{end}'
```

Both paths should show `maintenance-page-svc`. Then open the UI's URL in a browser and check you see the maintenance page, showing the return time or "Try again later." Test and preprod are IP-allowlisted, so check them from an allowlisted network.

There's no downtime when switching: the ingress controller reloads gracefully.

## 3. While maintenance is on

- Only scale the UI down if you need it stopped, for example for containment. Users already see the maintenance page, so scaling down doesn't affect them:
  ```bash
  kubectl -n $NS scale deployment $APP_SVC --replicas=0
  ```
  Note the replica count first (`values-<env>.yaml` in the UI repo, currently 2).
- `/health` returns the maintenance page with HTTP 200. Anything monitoring the UI's `/health` will report it as up.

## 4. Turn maintenance OFF

If you scaled the UI down, scale it back up to the count you noted (currently 2) and wait until it's ready:

```bash
kubectl -n $NS scale deployment $APP_SVC --replicas=2
kubectl -n $NS rollout status deployment/$APP_SVC
```

Point both ingress paths back at the app:

```bash
kubectl -n $NS patch ingress $INGRESS --type=json -p '[
  {"op":"replace","path":"/spec/rules/0/http/paths/0/backend/service/name","value":"'"$APP_SVC"'"},
  {"op":"replace","path":"/spec/rules/0/http/paths/1/backend/service/name","value":"'"$APP_SVC"'"}
]'
```

Check it:
- Run the `get ingress` command from step 2. Both paths should show `$APP_SVC`.
- The UI loads and redirects to `/sign-in`, and you can sign in.
- `https://<host>/health` returns the app's own health check, with `"status": "UP"`.

If you set a return time, clear it. Turning maintenance off doesn't reset it, so the next maintenance would show this one's date. Skip this if the other UI is still in maintenance and needs the message.

```bash
kubectl -n $NS set env deployment/maintenance-page RETURN_DATE- RETURN_TIME-
kubectl -n $NS rollout status deployment/maintenance-page
kubectl -n $NS logs deployment/maintenance-page | grep 'Maintenance page:'
```

The log should say `Maintenance page: Try again later.`

Finally, re-enable the UI's pipeline if you disabled it, and tell the team channel that maintenance is off.

## Deploy or update the maintenance page

The page is kept deployed in each namespace, so you only need this:
- the first time, in a new environment
- after a release changes `kubectl_deploy/`
- after a new image is published

Set `NS` as in [Before you start](#before-you-start). preprod and prod need someone in the `hmpps-community-payback-live` GitHub team.

**First deploy, or after `kubectl_deploy/` changes.** Run this from a clone of this repo, on an up-to-date `main`:

```bash
git switch main && git pull
kubectl -n $NS apply -f kubectl_deploy/
kubectl -n $NS rollout status deployment/maintenance-page
```

- `kubectl set env` only changes the variables you name, so it won't pick up other changes to the manifest, such as a new variable. `apply` does.
- `apply` resets `RETURN_DATE` and `RETURN_TIME` to empty. If maintenance is on with a return time, set it again afterwards (step 2).

**After a new image is published** (Actions → **Publish docker images** in this repo), restart the deployment so it pulls the new `latest`:

```bash
kubectl -n $NS rollout restart deployment/maintenance-page
kubectl -n $NS rollout status deployment/maintenance-page
```

A restart keeps the current `RETURN_DATE` and `RETURN_TIME`. It also re-reads the `hmpps-community-payback-support-emails` secret, so if the support address changes, a restart is all that's needed.

## Troubleshooting

| Problem | What to do |
| --- | --- |
| The page isn't shown after switching on | Check the ingress backends (step 2). If they still point at the app, someone may have deployed the UI, so run step 2 again. |
| Maintenance turned itself off | A Helm deploy of the UI reset the ingress. Run step 2 again and pause UI deploys. |
| The maintenance pod isn't ready, or is in `ImagePullBackOff` | Run `kubectl -n $NS describe pod -l app=maintenance-page`. If the image is missing, run **Publish docker images** in this repo's Actions, then `kubectl -n $NS rollout restart deployment/maintenance-page`. |
| The page shows the wrong return time, or "Try again later." when you set one | Check `kubectl -n $NS logs deployment/maintenance-page`. A `WARNING` means `RETURN_DATE` wasn't a real `YYYY-MM-DD` date. Set it again, or clear it with `RETURN_DATE- RETURN_TIME-`. Running `kubectl apply -f kubectl_deploy/` also resets both to empty. |
| Users get an error page after switching off | The UI has no ready pods. Check `kubectl -n $NS get pods -l app=$APP_SVC`. Switch maintenance back on while you fix it. |
| You need to restore the ingress exactly as the chart defines it | Redeploy the UI (re-run its latest deploy). This always points the ingress back at the app. |
