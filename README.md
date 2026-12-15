# k8s-counter

A tiny web app for learning Kubernetes, then Terraform and AWS: sign in, click
"+1", and see **which pod and which node** answered each click.

**Phase 1** (this page) runs everything on your laptop, for free.
**Phase 2** builds the AWS side with Terraform: start with
[docs/aws-account-setup.md](docs/aws-account-setup.md), then
[infra/README.md](infra/README.md).

## What you need

- Docker Desktop, running
- `kind` and `kubectl`: `brew install kind kubectl`
- Python 3.12+ only if you want to run the tests outside Docker

## Step 1: plain Docker (5 minutes)

```bash
docker compose up --build --scale app=3
```

Open http://localhost:8080, sign in with any name, and click. Three app
containers sit behind a small nginx load balancer, so the "served by" card and
the coloured strip change between containers. Stop with `Ctrl+C`, then
`docker compose down`.

This is the "before" picture: you started 3 copies by hand, and if one dies,
nobody restarts it. Kubernetes does that part for you.

## Step 2: a real Kubernetes cluster on your laptop

```bash
./scripts/kind-up.sh
```

This creates a 3-node cluster with `kind` (1 control plane + 2 workers, each a
Docker container), builds the image, loads it into the nodes, and applies
`k8s/overlays/local`. Open http://localhost:8080 again.

Now the card shows real pod names, pod IPs and node names. Turn on
**auto-click** and keep it running during the experiments below.

To delete everything: `./scripts/kind-down.sh`.

## Experiments

Run these with auto-click on and watch the page. Add `-n local` to every
command, or set it once with `kubectl config set-context --current --namespace=local`.

| Try this | Command | What to watch |
| --- | --- | --- |
| See what is running | `kubectl get pods -o wide` | Which node each pod landed on |
| Scale up | `kubectl scale deployment/counter --replicas=5` | New colours appear on the strip |
| Kill a pod | `kubectl delete pod <name>` | It disappears and a new one replaces it within seconds |
| Rolling update | `kubectl set env deployment/counter APP_VERSION=v2` | Pods are replaced one by one; the version on the card changes with no errors |
| Roll back | `kubectl rollout undo deployment/counter` | Back to the previous version |
| History | `kubectl rollout history deployment/counter` | Every version the Deployment remembers |
| Break readiness | `kubectl set env deployment/counter FORCE_NOT_READY=true` | New pods never become ready, so old ones keep serving (`maxUnavailable: 0`). Undo with `kubectl rollout undo deployment/counter` |
| Drain a node | `kubectl drain counter-worker --ignore-daemonsets --delete-emptydir-data` | Pods move to the other worker. Bring it back with `kubectl uncordon counter-worker` |
| Too-big requests | Edit `resources.requests.cpu` to `8` in `k8s/base/deployment.yaml`, re-apply | New pods stay `Pending`; `kubectl describe pod` says why |
| Autoscaling | `kubectl get hpa -w` in one terminal, then auto-click in several tabs | Replicas grow when CPU passes 60% of the request |
| Logs, one pod | `kubectl logs <pod>` | JSON lines; find a click by the request id on the page |
| Logs, all pods | `kubectl logs -l app=counter --prefix -f` | Every replica at once |
| Why did it crash? | `kubectl logs <pod> --previous` | Logs of the container before its restart |
| What did Kubernetes do? | `kubectl get events --sort-by=.lastTimestamp` | Scheduling, probe failures, restarts |
| See the final YAML | `kubectl kustomize k8s/overlays/local` | Base + overlay merged, exactly what gets applied |

## How the code is laid out

```
app/                  the Python app (FastAPI)
  main.py             routes, probes, request logging
  auth.py             sign-in: dev form locally, Amazon Cognito (OIDC) on AWS
  store.py            per-user counters in DynamoDB (atomic increments)
  podinfo.py          pod name, IP, node, namespace from the Downward API
  logs.py             one JSON log line per event
  static/index.html   the page
tests/                pytest, with DynamoDB mocked
Dockerfile            two-stage build, runs as a non-root user
docker-compose.yml    Step 1
k8s/
  base/               shared by every environment (each file is commented)
  overlays/local/     kind: 3 replicas, DynamoDB Local, dev sign-in, NodePort
  overlays/staging/   AWS staging (finished in Phase 3)
  overlays/production/AWS production (finished in Phase 4)
kind/cluster.yaml     the local cluster
scripts/              kind-up.sh, kind-down.sh
.github/workflows/    test.yml: tests, YAML check, image build, Terraform check
docs/                 aws-account-setup.md
infra/                Terraform for AWS (see infra/README.md)
```

## Run the tests

```bash
python3 -m venv .venv && source .venv/bin/activate
pip install -r requirements-dev.txt
pytest -q
```

## What comes next

- **Phase 2 (code ready):** Terraform creates the AWS side: state bucket, budget, VPC, EKS cluster, ECR, GitHub role, Fluent Bit, and each environment's table, pod role, Cognito pool and log group.
- **Phase 3:** staging on AWS: Cognito, DynamoDB, the pod's IAM role, and a public URL.
- **Phase 4:** production, and GitHub Actions deploying with an approval step.
- **Logs on AWS:** Fluent Bit ships the same JSON lines to CloudWatch.
