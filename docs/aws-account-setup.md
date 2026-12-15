# Setting up your AWS account (once, about 45 minutes)

Do these steps in order. Nothing here costs money. The first thing that costs
money is `terraform apply` in `infra/shared`, and you will read its plan first.

The idea behind every step: **the root user is the master key to the account,
so lock it away and never use it day to day.** You will work as an ordinary
admin user, and your Mac only ever gets short-lived credentials from
`aws login`, so there are no long-lived access keys on it.

## 1. Create the account

1. Go to <https://aws.amazon.com/> and choose **Create an AWS account**.
2. Use an email address you will keep (it becomes the root user's login), and a
   strong, unique password from a password manager.
3. Choose the **Paid plan** when asked. New accounts get $100 in credits on
   either plan, and up to $100 more for small starter tasks. The Free plan only
   allows a subset of services, ends after 6 months, and is not meant for
   things like an EKS cluster. Credits still apply on the paid plan; you pay
   only after they run out, and the budget alerts in step 3 warn you long before.
4. Add a payment card, verify your phone, and pick the free **Basic support**.

## 2. Lock down the root user

1. Sign in as root, open the account menu (top right) > **Security credentials**.
2. Under **Multi-factor authentication (MFA)**, choose **Assign MFA device**.
   A passkey (Touch ID on your Mac or your phone) or an authenticator app both
   work. Add a second device if you can, so losing a phone does not lock you out.
3. Check that **Access keys** is empty. Never create access keys for root.
4. From now on you only use root for the few things that need it (closing the
   account, changing the support plan).

## 3. Billing safety net

1. Account menu > **Account** > **IAM user and role access to Billing
   information** > **Edit** > tick **Activate IAM Access** > **Update**.
   Without this, your admin user cannot see costs.
2. **Billing and Cost Management** > **Billing preferences** > **Alert
   preferences** > turn on **AWS Free Tier alerts** and **CloudWatch billing
   alerts**, with your email.
3. The monthly budget (emails at $20 and $50 actual spend, and when the month is
   *forecast* to pass $50) is created by Terraform in `infra/bootstrap`, the very
   first thing you apply. If you would rather have it right now, create one in
   **Billing and Cost Management** > **Budgets** > **Create budget** > *Monthly
   cost budget* template, and skip the budget in bootstrap by setting
   `create_budget = false`.

## 4. Create your admin user (IAM)

1. Still as root, open **IAM** > **Users** > **Create user**.
2. User name: for example `dana-admin`. Tick **Provide user access to the AWS
   Management Console**, choose a password, and untick *Users must create a new
   password at next sign-in*.
3. Permissions: **Attach policies directly** > tick **AdministratorAccess** >
   **Create user**.
4. Open the new user > **Security credentials** > **Assign MFA device**.
5. Copy the **Console sign-in URL** shown on the user's page (it contains your
   12-digit account id). Sign out of root and sign in there as `dana-admin`.

Everything from here uses this user. (Companies use IAM Identity Center for
this instead, with many users and accounts; for one person it is more setup
than it is worth.)

## 5. Install the tools on your Mac

These are the official downloads for an **Intel Mac** (no Homebrew needed).
kubectl already came with Docker Desktop. Like `kind` in Phase 1, Terraform and
Helm go into `~/.local/bin`.

```bash
# AWS CLI v2: Amazon's official installer package (asks for your password)
curl -fLo /tmp/AWSCLIV2.pkg https://awscli.amazonaws.com/AWSCLIV2.pkg
sudo installer -pkg /tmp/AWSCLIV2.pkg -target /

mkdir -p ~/.local/bin

# Terraform: a single binary from HashiCorp (darwin_amd64 = Intel Mac)
TF=1.17.3
curl -fLo /tmp/terraform.zip https://releases.hashicorp.com/terraform/${TF}/terraform_${TF}_darwin_amd64.zip
unzip -o /tmp/terraform.zip terraform -d ~/.local/bin

# Helm: only needed to look around (Terraform installs the charts itself)
HELM=v4.3.3
curl -fL https://get.helm.sh/helm-${HELM}-darwin-amd64.tar.gz | tar -xz -C /tmp
mv /tmp/darwin-amd64/helm ~/.local/bin/

aws --version          # aws-cli/2.x
terraform version      # 1.17.x (1.10 or newer is required for S3 state locking)
helm version
kubectl version --client
```

If macOS says a binary "cannot be opened because the developer cannot be
verified", run `xattr -d com.apple.quarantine ~/.local/bin/terraform` (same for
`helm`). If `terraform` is "command not found", `~/.local/bin` is not on your
PATH yet: add `export PATH="$HOME/.local/bin:$PATH"` to `~/.zshrc` and open a
new terminal.

## 6. Connect the AWS CLI to your admin user

`aws login` (AWS CLI 2.32 or newer) signs the CLI in through the browser, the
same way you sign in to the console, and keeps short-lived credentials that
refresh themselves for up to 12 hours.

```bash
aws login --profile k8s-login
#   AWS Region: us-east-1
# A browser opens: choose your dana-admin session (or sign in as it).
```

Terraform's AWS provider cannot read `aws login` sessions directly yet, so add
a second profile that asks the CLI for the credentials. Open `~/.aws/config`
(for example `open -e ~/.aws/config`) and add at the end:

```ini
[profile k8s-admin]
credential_process = aws configure export-credentials --profile k8s-login --format process
region = us-east-1
```

Tell every tool to use that profile, then check who you are:

```bash
export AWS_PROFILE=k8s-admin       # add this line to ~/.zshrc to keep it
aws sts get-caller-identity
```

You should see your 12-digit account id and an ARN ending in
`user/dana-admin`. When the session expires after 12 hours, run
`aws login --profile k8s-login` again and carry on.

Next: [infra/README.md](../infra/README.md).
