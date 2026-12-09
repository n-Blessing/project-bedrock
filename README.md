# Project Bedrock — Online Boutique on Amazon EKS

**Author:** Blessing Namara (`blessingnmr5@gmail.com`)  
**Track:** AltSchool Africa — Barakat 2026 Third Semester Cloud Engineering Capstone  
**Region:** `us-east-1`

This repository deploys Google's Online Boutique (`microservices-demo` tag `v0.10.7`, 11 microservices) onto Amazon EKS (`1.37`, standard support) in `us-east-1` using Terraform, Amazon ElastiCache for Redis, AWS Secrets Manager, Amazon ECR, the AWS Load Balancer Controller (EKS Pod Identity), GitHub Actions with OIDC, and `kube-prometheus-stack` monitoring.

## Architecture

![Project Bedrock Architecture](architecture.png)

- **Networking (`terraform/vpc.tf`):** VPC `project-bedrock-vpc` (`10.0.0.0/16`) across `us-east-1a` and `us-east-1b` with two public subnets (`10.0.1.0/24`, `10.0.2.0/24`), two private subnets (`10.0.10.0/24`, `10.0.20.0/24`), one Internet Gateway, and one NAT Gateway.
- **Compute (`terraform/eks.tf`):** Amazon EKS cluster `project-bedrock-cluster` (`v1.37`, `STANDARD` support, `API` authentication mode, control-plane `api`, `audit`, and `authenticator` logs enabled) with managed node group `bedrock-nodes` (`3 × t3.medium`, `AL2023_x86_64_STANDARD`, min 2 / desired 3 / max 3 in private subnets).
- **Data & Secrets (`terraform/elasticache.tf`, `terraform/secrets.tf`):** ElastiCache Redis cluster `bedrock-cart-redis` (`cache.t4g.micro`, 1 node, plain Redis on port `6379` inside `bedrock-cache-subnets`, inbound `6379` restricted to `10.0.0.0/16`). Its endpoint (`<address>:6379`) is stored in Secrets Manager as `project-bedrock/cart-redis`.
- **Container Registry (`terraform/ecr.tf`):** 11 Amazon ECR repositories (`project-bedrock/<service>`) with `scan_on_push = true` and a lifecycle policy retaining the latest 10 images.
- **Ingress & Load Balancing (`k8s/ingress.yaml`):** AWS Load Balancer Controller in `kube-system` authenticated through EKS Pod Identity (`bedrock-lbc`), exposing `frontend` via `boutique-ingress` (`ingressClassName: alb`, health check `/_healthz`).
- **Access & CI/CD (`terraform/iam.tf`, `.github/workflows/`):** Read-only IAM user `bedrock-dev-view` (`ReadOnlyAccess` + EKS `AmazonEKSViewPolicy` access entry) and GitHub Actions OIDC role `bedrock-github-actions` (trusting `token.actions.githubusercontent.com` scoped to this repository, with `AmazonEKSClusterAdminPolicy`).
- **Cost Controls (`terraform/budget.tf`):** Monthly AWS Budget `bedrock-budget` ($20 USD limit filtered to `Project = barakat-2026-capstone`, alerting `blessingnmr5@gmail.com` at 80% actual spend).
- **Observability (`monitoring/kps-values.yaml`):** `kube-prometheus-stack` installed as Helm release `kps` in namespace `monitoring`.

## Prerequisites

- AWS account (`659791935803`) with root MFA enabled and a non-root IAM user for local Terraform bootstrap.
- Installed tools:
  - Git
  - Terraform `>= 1.11.0`
  - AWS CLI v2
  - `kubectl`
  - Helm 3
  - Docker with `buildx` (`linux/amd64` support)
  - `jq`
- S3 state bucket `bedrock-tfstate-altsoebar0260091` created in `us-east-1` with versioning and Block Public Access enabled.

## Rehearsal on the AWS Emulator

Before provisioning real AWS resources, the full Terraform stack in `terraform/` was rehearsed locally against the official AWS Emulator (`https://127.0.0.1:9297`):

1. Start the AWS Emulator on port `9297` (`aws-emulator -p 9297 --telemetry off`) and point the shell at `~/.aws/emulator/9297/` credentials and CA bundle.
2. Add a local gitignored `terraform/emulator_override.tf` pointing the backend to `local` (`emulator.tfstate`) so the S3 state bucket is not touched during rehearsal.
3. Run Terraform with `-var-file=emulator.tfvars` (`use_emulator = true`), which dynamically routes `ec2`, `eks`, `ecr`, `elasticache`, `iam`, `secretsmanager`, and `sts` endpoints to `https://127.0.0.1:9297` and skips `aws_budgets_budget` (`count = var.use_emulator ? 0 : 1`):
   ```bash
   cd terraform
   export TF_DATA_DIR=.terraform-emulator
   terraform init
   terraform apply -auto-approve -var-file=emulator.tfvars -no-color | tee ../evidence/emulator-apply.txt
   terraform plan -var-file=emulator.tfvars -no-color | tee ../evidence/emulator-replan.txt
   ```
4. Evidence committed in `evidence/emulator-apply.txt` (`66 added, 0 changed, 0 destroyed`) and `evidence/emulator-replan.txt` (`No changes.`).

## Deploy

1. **Bootstrap the Terraform S3 state bucket** (the only resource created outside Terraform):
   ```bash
   aws s3api create-bucket --bucket bedrock-tfstate-altsoebar0260091 --region us-east-1
   aws s3api put-bucket-versioning --bucket bedrock-tfstate-altsoebar0260091 \
     --versioning-configuration Status=Enabled
   aws s3api put-public-access-block --bucket bedrock-tfstate-altsoebar0260091 \
     --public-access-block-configuration BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true
   ```
2. **Provision core AWS infrastructure with Terraform:**
   ```bash
   cd terraform
   terraform init
   terraform apply
   terraform output -json > ../grading.json
   ```
3. **Configure `kubectl` and install the AWS Load Balancer Controller:**
   ```bash
   aws eks update-kubeconfig --name project-bedrock-cluster --region us-east-1
   helm repo add eks https://aws.github.io/eks-charts
   helm repo update
   VPC_ID=$(terraform -chdir=terraform output -raw vpc_id)
   helm upgrade --install aws-load-balancer-controller eks/aws-load-balancer-controller \
     -n kube-system \
     --set clusterName=project-bedrock-cluster \
     --set region=us-east-1 \
     --set vpcId="$VPC_ID" \
     --set serviceAccount.create=true \
     --set serviceAccount.name=aws-load-balancer-controller
   ```
4. **Build and push all 11 `linux/amd64` images to ECR** (tagged with the 40-character `main` commit SHA) and deploy the Online Boutique Helm chart + ALB Ingress:
   ```bash
   ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
   PREFIX="${ACCOUNT_ID}.dkr.ecr.us-east-1.amazonaws.com/project-bedrock"
   TAG=$(git rev-parse HEAD)
   REDIS=$(aws secretsmanager get-secret-value --secret-id project-bedrock/cart-redis \
     --query SecretString --output text)

   helm upgrade --install onlineboutique ./helm-chart \
     -n online-boutique --create-namespace \
     -f helm/values-eks.yaml \
     --set images.repository="$PREFIX" \
     --set images.tag="$TAG" \
     --set cartDatabase.connectionString="$REDIS" \
     --wait --timeout 10m

   kubectl apply -f k8s/ingress.yaml
   ```
5. **Verify `/_healthz` and checkout flow** against the `boutique-ingress` ALB hostname.
6. **Install `kube-prometheus-stack` monitoring:**
   ```bash
   helm upgrade --install kps oci://ghcr.io/prometheus-community/charts/kube-prometheus-stack \
     -n monitoring --create-namespace \
     -f monitoring/kps-values.yaml \
     --wait --timeout 10m
   ```

## Pipeline

GitHub Actions automates infrastructure changes and application delivery using AWS OIDC (`bedrock-github-actions`) with zero static AWS keys stored in GitHub:

- **`.github/workflows/terraform.yml`:**
  - Triggers on `pull_request` and `push` to `main` for `terraform/**`.
  - On pull requests, runs `terraform fmt -check`, `terraform init`, `terraform validate`, and `terraform plan`, posting the plan as a PR comment beginning with `### Terraform plan`.
  - On push to `main`, runs `terraform apply -auto-approve` inside the protected `production` GitHub environment requiring reviewer approval.
- **`.github/workflows/deploy.yml`:**
  - Triggers on `push` to `main` for `src/**`, `helm/**`, or `k8s/**`, and via `workflow_dispatch`.
  - Builds and pushes all 11 microservice images in parallel for `linux/amd64` tagged with `${{ github.sha }}`.
  - Fetches the Redis connection string from AWS Secrets Manager, runs `helm upgrade --install onlineboutique`, applies `k8s/ingress.yaml`, and verifies HTTP `200` from `http://<ALB>/_healthz`.

## Teardown

Follow these steps **in exact order**. Deleting the Ingress first ensures the AWS Load Balancer Controller removes the ALB and its security groups before Terraform deletes the VPC.

1. Delete the Ingress and wait until the ALB is completely removed from EC2 Load Balancers:
   ```bash
   kubectl delete -f k8s/ingress.yaml
   ```
2. Uninstall the Helm releases:
   ```bash
   helm uninstall kps -n monitoring
   helm uninstall onlineboutique -n online-boutique
   helm uninstall aws-load-balancer-controller -n kube-system
   ```
3. Destroy the Terraform-managed AWS infrastructure:
   ```bash
   cd terraform
   terraform destroy
   ```
4. *(Final cleanup after grading is published only)* Delete any remaining access key on `bedrock-dev-view` (if not removed by Terraform), then empty and delete the Terraform state bucket `bedrock-tfstate-altsoebar0260091`.

Run steps 1–3 at the end of every work session to control hourly EKS/NAT/ALB/Redis costs.

## Submission

| Field | Value |
|---|---|
| **Full Name** | Blessing Namara |
| **Student ID** | `altsoebar0260091` (`ALT/SOE/BAR/026/0091`) |
| **AWS Account ID** | `659791935803` |
| **AWS Region** | `us-east-1` |
| **Git Repository** | `https://github.com/n-Blessing/project-bedrock` |
| **Store URL (ALB)** | `http://k8s-onlinebo-boutique-acadca723c-970554123.us-east-1.elb.amazonaws.com` |
| **Grader IAM User** | `bedrock-dev-view` *(read-only access key & console credentials shared privately in the submission Google Doc only — never committed to Git)* |

### Submission Artifacts in Repository
- `submission.json` — student metadata, AWS account ID, repository URL, and live ALB `store_url`
- `grading.json` — generated via `terraform -chdir=terraform output -json > grading.json` (8 non-sensitive outputs)
- `architecture.png` — complete AWS/EKS/OIDC architecture diagram
- `evidence/emulator-apply.txt` & `evidence/emulator-replan.txt` — Stage 1 AWS Emulator rehearsal logs
- `evidence/grafana-boutique.png` — Stage 7 Grafana namespace pods dashboard screenshot
