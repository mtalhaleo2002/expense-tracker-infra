# Expense Tracker · Infrastructure & Delivery

**Infrastructure as Code, CI/CD and monitoring for the Expense Tracker DEV environment on AWS.**

This repository is the entry point of the project. It provisions the complete DEV environment with **Terraform**, builds the DevOps control server with the **AWS CLI**, and contains the **Jenkins** pipeline that plans, approves, applies and destroys the infrastructure. Application code and server configuration live in three sibling repositories (see [Repository map](#repository-map)).

| | |
|---|---|
| **Client brief** | Mock Hackathon #1, DevOps deployment RFP |
| **Environment** | DEV (PRD on Amazon EKS planned for phase 2) |
| **Cloud / Region** | AWS · `ap-south-1` (Mumbai) |
| **Owner** | Talha |

> **Status legend:** ✅ delivered · 🚧 in progress, this section will be completed as the work progresses

---

## Table of contents

1. [Solution overview](#solution-overview)
2. [Architecture](#architecture)
3. [Repository map](#repository-map)
4. [Deliverables status](#deliverables-status)
5. [Prerequisites](#prerequisites)
6. [Step 1: DevOps EC2 with the AWS CLI (D1)](#step-1-devops-ec2-with-the-aws-cli-d1)
7. [Step 2: Configure tooling with Ansible (D3)](#step-2-configure-tooling-with-ansible-d3)
8. [Step 3: Terraform DEV environment (D2)](#step-3-terraform-dev-environment-d2)
9. [Step 4: Jenkins pipelines (D4)](#step-4-jenkins-pipelines-d4)
10. [Monitoring and alerting (D5)](#monitoring-and-alerting-d5)
11. [Variables and credentials](#variables-and-credentials)
12. [Security](#security)
13. [Cost control](#cost-control)
14. [Teardown](#teardown)
15. [Screenshot gallery](#screenshot-gallery)
16. [Roadmap: PRD on EKS](#roadmap-prd-on-eks)

---

## Solution overview

| Component | What it is | Built by |
|---|---|---|
| DevOps EC2 | Control server running Jenkins, Prometheus and Grafana | AWS CLI script |
| VPC | 2 public + 2 private subnets across 2 AZs, IGW, route tables | Terraform |
| Frontend EC2 | Nginx serving the React build (public subnet) | Terraform + Jenkins |
| Backend EC2 | Node.js API on port 5000 under systemd (public subnet) | Terraform + Jenkins |
| RDS PostgreSQL | `db.t3.micro`, private subnets, encrypted, no public access | Terraform |
| Remote state | S3 bucket with native lockfile | Terraform backend |
| Monitoring | Prometheus scrapes node_exporter on all servers; Grafana dashboards and alert | Ansible |

**Delivery flow**

```
Developer ── git push ──► GitHub ── webhook ──► Jenkins (DevOps EC2)
                                                   │
                       ┌───────────────────────────┼───────────────────────────┐
                       ▼                           ▼                           ▼
              Infra pipeline              Frontend pipeline            Backend pipeline
        fmt/validate → plan →         lint → build → rsync →      install → deploy over SSH →
        approval → apply              Nginx → smoke test          restart → /health check
                       │                           │                           │
                       ▼                           ▼                           ▼
              VPC, EC2s, RDS, SGs          Frontend EC2 :80  ──────►  Backend EC2 :5000 ──► RDS :5432
```

---

## Architecture

![DEV architecture](docs/architecture.png)

> 🚧 Diagram to be exported from draw.io / Excalidraw to `docs/architecture.png`.

**Traffic rules (security groups are chained):**

| From | To | Port | Purpose |
|---|---|---|---|
| Internet | Frontend SG | 80 (443 bonus) | Users open the web app |
| Internet / Frontend SG | Backend SG | 5000 | Browser calls the API |
| Backend SG | RDS SG | 5432 | API reads/writes the database |
| DevOps SG | Frontend SG, Backend SG | 22 | Jenkins deploys over SSH |
| DevOps SG | Frontend SG, Backend SG | 9100 | Prometheus scrapes node_exporter |
| Admin IP only | DevOps SG | 22, 8080, 3000, 9090 | SSH, Jenkins, Grafana, Prometheus |

---

## Repository map

The project follows a **poly-repo** layout: one concern per repository, each with its own README and Jenkinsfile.

| Repository | Holds | Pipeline |
|---|---|---|
| [expense-tracker-infra](https://github.com/mtalhaleo2002/expense-tracker-infra) *(this repo)* | Terraform modules and envs, DevOps EC2 CLI script, architecture diagram | D4.1 Terraform |
| [expense-tracker-frontend](https://github.com/mtalhaleo2002/expense-tracker-frontend) | React (Vite) app, Nginx config | D4.2 Frontend |
| [expense-tracker-backend](https://github.com/mtalhaleo2002/expense-tracker-backend) | Node.js + Express API, migration, systemd unit | D4.3 Backend |
| [expense-tracker-ansible](https://github.com/mtalhaleo2002/expense-tracker-ansible) | Roles for Jenkins, Prometheus, Grafana, node_exporter; dashboard JSON | Run manually |

**Layout of this repository**

```
expense-tracker-infra/
├── scripts/
│   └── create-devops-ec2.sh      # D1: DevOps EC2 via AWS CLI
├── modules/                      # reusable, environment-agnostic
│   ├── vpc/
│   ├── security-groups/
│   ├── ec2/                      # used for both frontend and backend
│   └── rds/
├── envs/
│   ├── dev/                      # main.tf, backend.tf, variables.tf, dev.tfvars, outputs.tf
│   └── prd/                      # placeholder for phase 2 (EKS)
├── docs/
│   ├── architecture.png
│   └── screenshots/
├── Jenkinsfile                   # D4.1 Terraform pipeline
├── .gitignore                    # .terraform/, *.tfstate*, *.pem, .env
└── README.md
```

---

## Deliverables status

| ID | Deliverable | Status |
|---|---|---|
| D1 | DevOps EC2 via AWS CLI script | 🚧 |
| D3 | Ansible: Jenkins, Prometheus, Grafana, node_exporter | 🚧 |
| D2 | Terraform modules + DEV environment, S3 remote state | 🚧 |
| D4.1 | Terraform pipeline with approval and destroy | 🚧 |
| D4.2 | Frontend pipeline | 🚧 |
| D4.3 | Backend pipeline | 🚧 |
| D5 | Prometheus targets, Grafana dashboard, alert | 🚧 |
| D6 | READMEs, architecture diagram, demo | 🚧 |

---

## Prerequisites

| Tool | Version used |
|---|---|
| AWS CLI | v2 |
| Terraform | 1.x (pinned in `versions.tf`) |
| Ansible | core 2.17 |
| Git | 2.x |
| An AWS account | with an IAM user for the CLI and a budget alert configured |
| An SSH key pair | for GitHub; the EC2 key pair is created by the D1 script |

```bash
aws configure                    # region ap-south-1, output json
aws sts get-caller-identity      # confirm the right account/user
```

---

## Step 1: DevOps EC2 with the AWS CLI (D1)

The control server is the only resource not built by Terraform. It is created by a committed, readable script with no hard-coded secrets.

```bash
cd scripts
chmod +x create-devops-ec2.sh
./create-devops-ec2.sh
```

**What the script creates**

| Resource | Details |
|---|---|
| Key pair | `talha-devops-key`; the `.pem` is saved locally with `chmod 400` and never committed |
| Security group | `talha-devops-sg`; ports 22, 8080, 3000, 9090 from the admin IP only |
| IAM role + instance profile | `talha-devops-role`, so Jenkins runs Terraform without stored access keys |
| EC2 instance | Ubuntu 24.04, `t3.medium`, 20 GB gp3 root volume, name `talha-devops-ec2` |
| Tags | `Project`, `Student`, `Env=devops`, `ManagedBy=aws-cli` |

The script prints the **instance ID** and **public IP** at the end.

**Verify**

```bash
aws ec2 describe-instances \
  --filters Name=tag:Project,Values=expense-tracker \
  --query "Reservations[].Instances[].[InstanceId,State.Name,PublicIpAddress]" \
  --output table

ssh -i ~/.ssh/talha-devops-key.pem ubuntu@<DEVOPS_PUBLIC_IP>
```

> 🚧 Final script options and outputs will be documented once the script is committed.

---

## Step 2: Configure tooling with Ansible (D3)

Configuration lives in [expense-tracker-ansible](https://github.com/mtalhaleo2002/expense-tracker-ansible).

```bash
ansible-playbook -i inventory/hosts.ini site.yml --ask-vault-pass
```

| Service | URL |
|---|---|
| Jenkins | `http://<DEVOPS_PUBLIC_IP>:8080` |
| Prometheus | `http://<DEVOPS_PUBLIC_IP>:9090` |
| Grafana | `http://<DEVOPS_PUBLIC_IP>:3000` |

> 🚧 Roles, service mode (systemd or Docker) and idempotency results will be added after D3.

---

## Step 3: Terraform DEV environment (D2)

```bash
cd envs/dev
terraform init                       # S3 remote state with lockfile
terraform fmt -check -recursive
terraform validate
terraform plan  -var-file=dev.tfvars -out=tfplan
terraform apply tfplan
terraform output
```

The database password is **never** stored in `dev.tfvars`; it is supplied as `TF_VAR_db_password` (from the Jenkins Credentials store).

**Outputs consumed by the app pipelines**

| Output | Used by |
|---|---|
| `frontend_public_ip` | Frontend pipeline (deploy target, smoke test) |
| `backend_public_ip` | Backend pipeline (deploy target) and frontend build (`VITE_API_URL`) |
| `rds_endpoint` | Backend pipeline (`DB_HOST`) |

**Acceptance check:** a second `terraform plan` after apply shows *No changes*.

> 🚧 Module inputs/outputs tables will be added after D2.

---

## Step 4: Jenkins pipelines (D4)

All three pipelines use **Pipeline from SCM** and are triggered by **GitHub webhooks** on push to `main`. Each has a `post` block reporting success or failure.

| Pipeline | Repo | Stages |
|---|---|---|
| `infra-terraform` | this repo | Checkout → fmt/validate → init → plan (artifact) → manual approval → apply → publish outputs |
| `frontend-deploy` | frontend | Checkout → lint → build with `VITE_API_URL` → rsync to EC2 → Nginx → smoke test |
| `backend-deploy` | backend | Checkout → install → package → deploy over SSH with credentials → migrate → restart → `/health` check |

**Destroy option:** the infra pipeline has a boolean parameter `DESTROY`. When ticked, it runs `terraform plan -destroy`, waits for manual approval, and then destroys the DEV environment.

> 🚧 Pipeline run links and webhook setup notes will be added after D4.

---

## Monitoring and alerting (D5)

| Scrape job | Target |
|---|---|
| `prometheus` | `localhost:9090` |
| `devops` | DevOps EC2 `:9100` |
| `frontend` | Frontend EC2 private IP `:9100` |
| `backend` | Backend EC2 private IP `:9100` |

- **Dashboard:** CPU, memory, disk and network per server (JSON committed in the ansible repo)
- **Alert:** `InstanceDown` fires when a target is unreachable for 1 minute
- **Test:** `sudo systemctl stop node_exporter` on one server, the target goes DOWN and the alert fires

> 🚧 Final dashboard and alert rule will be linked after D5.

---

## Variables and credentials

Names only. **No values are stored in Git.**

**Terraform variables** (`envs/dev/variables.tf`)

| Name | Description | Source |
|---|---|---|
| `aws_region` | AWS region | `dev.tfvars` |
| `project` / `env` / `owner` | Naming and tagging | `dev.tfvars` |
| `vpc_cidr` | VPC CIDR block | `dev.tfvars` |
| `instance_type` | Frontend/backend EC2 size | `dev.tfvars` |
| `db_name` / `db_username` | RDS database and user | `dev.tfvars` |
| `db_password` | RDS master password | `TF_VAR_db_password` from Jenkins credential |
| `devops_sg_id` | DevOps EC2 security group (SSH and 9100 source) | `dev.tfvars` |

**Jenkins credentials**

| Credential ID | Type | Used by |
|---|---|---|
| `dev-db-password` | Secret text | Infra and backend pipelines |
| `dev-db-user` | Secret text | Backend pipeline |
| `dev-ec2-ssh-key` | SSH username with private key | Frontend and backend pipelines |
| `github-webhook` | GitHub (if required) | Webhook triggers |

AWS access for Jenkins comes from the **EC2 instance role**; no AWS keys exist on the server.

**Ansible secrets:** Grafana and Jenkins admin passwords are stored in Ansible Vault.

---

## Security

- No AWS keys, DB passwords, `.pem` files or admin passwords in any repository. Checked with `git log -p | grep -i password`.
- SSH is never open to `0.0.0.0/0`; only the admin IP and the DevOps security group are allowed.
- RDS sits in private subnets with `publicly_accessible = false` and `storage_encrypted = true`.
- Security groups are chained by **SG reference**, not by IP ranges, so only the intended tier can talk to the next.
- Jenkins uses an IAM instance role instead of long-lived access keys.
- Grafana default `admin/admin` password is changed by Ansible.
- `.gitignore` excludes `.terraform/`, `*.tfstate*`, `*.pem`, `.env`.

## Cost control

| Resource | Size | Notes |
|---|---|---|
| DevOps EC2 | `t3.medium` | Needed for Jenkins + Prometheus + Grafana (~4 GB RAM) |
| Frontend / backend EC2 | `t3.micro` | Free-tier eligible |
| RDS | `db.t3.micro`, single-AZ, 20 GB | `skip_final_snapshot = true` for DEV |
| NAT Gateway | none | Avoided to keep cost near zero |

- AWS Budget alert of **USD 10/month** is active.
- Every resource is tagged (`Project`, `Student`, `Env`, `ManagedBy`) so it can be found and cleaned up.

## Teardown

Mandatory within 24 hours of the hackathon unless the instructor asks to keep the environment.

1. **DEV environment:** run the `infra-terraform` pipeline with `DESTROY = true` and approve.
2. **DevOps EC2:** terminate it and clean up its supporting resources with the AWS CLI:

```bash
aws ec2 terminate-instances --instance-ids <DEVOPS_INSTANCE_ID>
aws ec2 wait instance-terminated --instance-ids <DEVOPS_INSTANCE_ID>
aws ec2 delete-security-group --group-id <DEVOPS_SG_ID>
aws ec2 delete-key-pair --key-name talha-devops-key
```

3. **Verify nothing is left:**

```bash
aws resourcegroupstaggingapi get-resources \
  --tag-filters Key=Project,Values=expense-tracker \
  --query "ResourceTagMappingList[].ResourceARN"
```

> The S3 state bucket is kept until phase 2 or deleted last, after `terraform destroy` succeeds.

---

## Screenshot gallery

| D1: DevOps EC2 running | D3: Jenkins up |
|---|---|
| ![DevOps EC2](docs/screenshots/01-devops-ec2.png) | ![Jenkins](docs/screenshots/02-jenkins-home.png) |

| D2: terraform output | D4.1: Infra pipeline green |
|---|---|
| ![terraform output](docs/screenshots/03-terraform-output.png) | ![Infra pipeline](docs/screenshots/04-pipeline-infra.png) |

| D4.2: Frontend pipeline green | D4.3: Backend pipeline green |
|---|---|
| ![Frontend pipeline](docs/screenshots/05-pipeline-frontend.png) | ![Backend pipeline](docs/screenshots/06-pipeline-backend.png) |

| D5: Prometheus targets all UP | D5: Grafana dashboard |
|---|---|
| ![Prometheus targets](docs/screenshots/07-prometheus-targets.png) | ![Grafana](docs/screenshots/08-grafana-dashboard.png) |

| D5: Alert firing | Live app on AWS |
|---|---|
| ![Alert](docs/screenshots/09-alert-firing.png) | ![Live app](docs/screenshots/10-live-app.png) |

> 🚧 Screenshots are added as each deliverable is completed.

---

## Roadmap: PRD on EKS

Phase 2 will add `envs/prd/`, reusing the `vpc` and `rds` modules and adding an `eks` module. Both apps will be containerised and pushed to Amazon ECR, pipelines will gain a `dev`/`prd` parameter with a promotion gate, and Prometheus/Grafana will be extended to scrape the cluster. Modules are already environment-agnostic and state is kept per environment to make this straightforward.

