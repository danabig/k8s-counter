# infra/: the AWS side, in Terraform

**Phase 2.** Everything on AWS is created from this folder: no console
clicking, so `terraform destroy` can always remove it again.

Do [docs/aws-account-setup.md](../docs/aws-account-setup.md) first. Then, in
every terminal you use here:

```bash
export AWS_PROFILE=k8s-admin
aws sts get-caller-identity      # if this fails: aws login --profile k8s-login
```

## The layout, and why it is split up

```
infra/
  bootstrap/          S3 bucket for Terraform state + the budget alert  (once, free)
  shared/             VPC, EKS cluster, nodes, add-ons, ECR, GitHub role, Fluent Bit
  modules/app-env/    one environment: DynamoDB, pod role, Cognito, logs, CloudFront
  envs/staging/       calls app-env with staging values
  envs/production/    calls app-env with production values
  backend.hcl         made in step 1, tells the folders above where state lives
```

Each folder is a separate **root module** with its own state file. That keeps
the blast radius small: a broken `terraform apply` in `envs/staging` cannot
touch production or the cluster, and you can destroy the expensive cluster in
`shared/` while the cheap per-environment parts stay.

## The Terraform loop

Every folder works the same way:

| Command | What it does |
| --- | --- |
| `terraform init` | Downloads providers and modules into `.terraform/`, connects to the state bucket |
| `terraform plan` | Compares the code with the real AWS account and **prints what would change**. Changes nothing |
| `terraform apply` | Shows the plan again and asks `yes` before changing anything |
| `terraform output` | Prints the folder's outputs (addresses, names, ids) |
| `terraform destroy` | Plans and applies the removal of everything the folder created |

Read every plan. `+` is create, `~` is change in place, `-/+` is **replace**
(delete, then create: watch for this one), `-` is delete.

## Step 1: bootstrap (free, 1 minute)

```bash
cd infra/bootstrap
terraform init
terraform plan  -var alert_email=you@example.com
terraform apply -var alert_email=you@example.com
terraform output -raw backend_hcl > ../backend.hcl
```

Creates the state bucket `k8s-counter-tfstate-<account id>` (versioned,
encrypted, private) and a $50 monthly budget that emails you at $20, $50, and
when the month is forecast to pass $50. AWS emails you once to confirm the
budget subscription.

This folder's own state stays in `bootstrap/terraform.tfstate` on your Mac,
because the bucket cannot store the state of its own creation. That is the
classic chicken-and-egg of Terraform state. Keep the file; it is small and
holds no secrets.

## Step 2: shared (costs money, about 20 minutes)

```bash
cd ../shared
terraform init -backend-config=../backend.hcl
terraform plan                # about 60 resources; read it
terraform apply               # 15 to 20 minutes, mostly the EKS control plane
$(terraform output -raw kubeconfig_command)
kubectl get nodes -o wide     # 2 nodes, Ready, each with a public IP
kubectl get pods -A           # the add-ons
```

What you get, file by file:

| File | Creates | Lesson |
| --- | --- | --- |
| `vpc.tf` | VPC, 2 public subnets in 2 zones, internet gateway | Networking; why we skip the NAT gateway |
| `eks.tf` | EKS control plane, core add-ons, your admin access | Managed Kubernetes; access entries |
| `nodes.tf` | Node IAM role, managed node group | What a node needs; `node_count` |
| `addons.tf` | CoreDNS, metrics-server, AWS Load Balancer Controller | Add-ons; Pod Identity; Helm from Terraform |
| `ecr.tf` | Private image registry, keeps the last 20 images | Where the cluster pulls images from |
| `github.tf` | GitHub OIDC provider, deploy role, its cluster access | Deploying with no stored keys |
| `logging.tf` | Fluent Bit DaemonSet, its IAM role, `/counter/other` | Shipping logs off the nodes |

### Things to try once it is up

```bash
terraform plan -var node_count=1     # one "~" change: desired_size 2 -> 1
terraform apply -var node_count=1    # watch: kubectl get nodes -w
terraform apply                      # back to 2
kubectl top nodes                    # works because of metrics-server
kubectl -n kube-system get pods -l app.kubernetes.io/name=aws-for-fluent-bit -o wide   # one per node
aws eks list-pod-identity-associations --cluster-name counter   # pod -> IAM role links
```

Each `terraform apply` without `-var node_count=1` goes back to the default of
2, because the code is the source of truth. To keep 1 node by default, create
`shared/terraform.tfvars` with `node_count = 1` (`*.tfvars` is git-ignored).

## Step 3: staging and production (almost free, 1 minute each)

Needs the cluster from step 2, because each environment links its pod role
to the cluster.

```bash
cd ../envs/staging
terraform init -backend-config=../../backend.hcl
terraform apply
terraform output configmap_values     # what k8s/overlays/staging/config.yaml needs

cd ../production                      # the same, with deletion protection on
terraform init -backend-config=../../backend.hcl
terraform apply
```

Each creates a DynamoDB table, an IAM role that can touch only that table, the
Pod Identity link to `ServiceAccount counter` in its namespace, a Cognito user
pool with a hosted login page, a log group `/counter/<env>` with saved Logs
Insights queries, and (in Phase 3) a CloudFront HTTPS address.

Compare `envs/staging/main.tf` and `envs/production/main.tf`: the only
difference is `protect_data`. That is the point of a module.

**Phase 3** then deploys the app with an Ingress (which makes the shared load
balancer), runs `terraform apply -var enable_public_url=true` here to put
CloudFront in front of it, and fills in the overlay from `configmap_values`.

## Tear down and bring back

The cluster costs about $5 a day even when idle. When you stop for more than a
day or two:

```bash
# Phase 3 onwards: delete the Ingresses first, so the controller removes the
# load balancer (Terraform did not create it, so Terraform cannot delete it).
kubectl delete ingress --all -n staging
kubectl delete ingress --all -n production

cd infra/shared
terraform destroy          # about 10 minutes
```

The state bucket, budget, DynamoDB tables, Cognito pools and log groups stay;
they cost cents. To come back: `terraform apply` in `shared/`, then
`terraform apply` in each `envs/` folder (to re-link the pod roles to the new
cluster), then deploy the app again.

## What this costs

| Item | About, per month left running | Per day |
| --- | --- | --- |
| EKS control plane | $73 | $2.40 |
| 2 x t3.medium nodes + 20 GB disks | $64 | $2.10 |
| Public IPv4 addresses (2 nodes) | $7 | $0.25 |
| Load balancer (from Phase 3) | $16 + $7 for its IPs | $0.75 |
| CloudFront, DynamoDB, Cognito, ECR, CloudWatch Logs, S3 | under $2 | |

Roughly $5 a day with the cluster up, and cents with it torn down. Check the
real numbers in **Billing and Cost Management > Cost Explorer**, grouped by the
`Project` tag, a day after you start.

## Deliberate shortcuts (and what a company would do)

- **Nodes in public subnets, no NAT gateway.** Saves about $33 a month. A real
  setup puts nodes in private subnets behind a NAT gateway.
- **One cluster for staging and production.** Real teams often use separate
  clusters or separate AWS accounts.
- **Kubernetes API open to the internet** (still needs AWS credentials).
  Set `api_allowed_cidrs` to your IP to lock it down.
- **CloudFront talks to the load balancer over plain HTTP.** Fine for a demo;
  with a domain you would add a certificate to the load balancer too.
