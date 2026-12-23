# Expense Tracker · Infrastructure & Delivery

**Infrastructure as Code, CI/CD and monitoring for the Expense Tracker DEV environment on AWS.**

This repository is the entry point of the project. It builds the DevOps control server with the **AWS CLI**, provisions the complete DEV environment with **Terraform**, and contains the **Jenkins** pipeline that plans, approves, applies and destroys that infrastructure. Application code and server configuration live in three sibling repositories (see [Repository map](#repository-map)).

| | |
|---|---|
| **Client brief** | Mock Hackathon #1, DevOps deployment RFP |
| **Environment** | DEV (PRD on Amazon EKS planned for phase 2) |
| **Cloud / Region** | AWS · `ap-south-1` (Mumbai) |
| **Live app** | http://13.207.184.28 *(public IPs change if the environment is rebuilt)* |
| **Owner** | Talha |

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
16. [Demo script (3 minutes)](#demo-script-3-minutes)
17. [Roadmap: PRD on EKS](#roadmap-prd-on-eks)

---

## Solution overview

| Component | What it is | Built by |
|---|---|---|
| DevOps EC2 | `t3.medium`, Ubuntu 24.04, default VPC. Runs Jenkins, Prometheus, Grafana | AWS CLI script |
| VPC | `10.0.0.0/16`; public `10.0.1.0/24`, `10.0.2.0/24`; private `10.0.11.0/24`, `10.0.12.0/24`; AZs `ap-south-1a/b`; IGW and route tables | Terraform |
| Frontend EC2 | `t3.micro`, Nginx serving the React build and proxying `/api/` to the backend (public subnet) | Terraform + Ansible + Jenkins |
| Backend EC2 | `t3.micro`, Node.js 22 API on port 5000 under systemd (public subnet) | Terraform + Ansible + Jenkins |
| RDS | PostgreSQL 16, `db.t3.micro`, private subnets, no public access | Terraform |
| Remote state | S3 bucket with encryption and native lockfile | Terraform backend |
| Monitoring | Prometheus scrapes node_exporter on all 3 servers; Grafana dashboard; alert rules | Ansible |

**Delivery flow**

```
Developer ── git push ──► GitHub ── webhook ──► Jenkins (DevOps EC2 :8080)
                                                   │
                       ┌───────────────────────────┼───────────────────────────┐
                       ▼                           ▼                           ▼
              Infra pipeline              Frontend pipeline            Backend pipeline
        fmt/validate → plan →         lint → build → rsync →      test → package → deploy →
        approval → apply → outputs    Nginx reload → smoke test   restart → /health check
                       │                           │                           │
                       ▼                           ▼                           ▼
              VPC, EC2s, RDS, SGs     User ─► Frontend EC2 :80 ─/api/─► Backend EC2 :5000 ─► RDS :5432
```

---

## Architecture

![DEV architecture](docs/screenshots/architecture.png)

**Security groups are chained by SG reference, not IP ranges:**

| From | To | Port | Purpose |
|---|---|---|---|
| Internet | Frontend SG | 80 | Users open the web app |
| Frontend SG | Backend SG | 5000 | Nginx proxies `/api/` to the API (backend is not reachable from the internet on 5000) |
| Backend SG | RDS SG | 5432 | API reads/writes the database |
| DevOps SG | Frontend SG, Backend SG | 22 | Jenkins and Ansible over SSH |
| DevOps SG | Frontend SG, Backend SG | 9100 | Prometheus scrapes node_exporter |
| Admin IP only | DevOps SG | 22, 8080, 3000, 9090 | SSH, Jenkins, Grafana, Prometheus |
| GitHub webhook ranges | DevOps SG | 8080 | GitHub push events to Jenkins |

---

## Repository map

The project follows a **poly-repo** layout: one concern per repository, each with its own README and pipeline.

| Repository | Holds | Pipeline |
|---|---|---|
| [expense-tracker-infra](https://github.com/mtalhaleo2002/expense-tracker-infra) *(this repo)* | DevOps EC2 CLI script, Terraform modules and envs, architecture diagram | D4.1 Terraform |
| [expense-tracker-frontend](https://github.com/mtalhaleo2002/expense-tracker-frontend) | React (Vite) app | D4.2 Frontend |
| [expense-tracker-backend](https://github.com/mtalhaleo2002/expense-tracker-backend) | Node.js + Express API with startup migration | D4.3 Backend |
| [expense-tracker-ansible](https://github.com/mtalhaleo2002/expense-tracker-ansible) | Roles for Jenkins, Prometheus, Grafana, node_exporter, Nginx, Node.js; Grafana dashboard JSON | Run manually |

**Layout of this repository**

```
expense-tracker-infra/
├── scripts/
│   └── create-devops-ec2.sh      # D1: DevOps EC2 via AWS CLI (idempotent)
├── modules/                      # reusable, environment-agnostic
│   ├── vpc/
│   ├── security-groups/
│   ├── ec2/                      # used for both frontend and backend
│   └── rds/
├── envs/
│   ├── dev/                      # main.tf, backend.tf, variables.tf, dev.tfvars, outputs.tf
│   └── prd/                      # .gitkeep placeholder for phase 2 (EKS)
├── docs/
│   ├── architecture.png
│   └── screenshots/
├── Jenkinsfile                   # D4.1 Terraform pipeline
├── .gitignore                    # .terraform/, *.tfstate*, tfplan, *.pem, .env
└── README.md
```

---

## Deliverables status

| ID | Deliverable | Status |
|---|---|---|
| D1 | DevOps EC2 via AWS CLI script | ✅ |
| D3 | Ansible: Jenkins, Prometheus, Grafana, node_exporter (idempotent, `changed=0` on rerun) | ✅ |
| D2 | Terraform modules + DEV environment, S3 remote state with locking (19 resources) | ✅ |
| D4.1 | Terraform pipeline with approval and destroy option | ✅ |
| D4.2 | Frontend pipeline, webhook-triggered | ✅ |
| D4.3 | Backend pipeline, webhook-triggered | ✅ |
| D5 | All Prometheus targets UP, Grafana dashboard, alert fired in test | ✅ |
| D6 | READMEs, architecture diagram, demo | 🚧 |

---

## Prerequisites

| Tool | Purpose |
|---|---|
| AWS CLI v2 | Run the D1 script; `aws configure` with region `ap-south-1` |
| Terraform 1.x | Local `fmt`/`validate` (the pipeline runs the real apply) |
| Ansible core 2.17 | Configure the servers |
| Git + SSH key | Push to GitHub |
| AWS account | IAM user for the CLI, AWS Budget alert of USD 10 |

```bash
aws sts get-caller-identity      # confirm the right account and user
```

---

## Step 1: DevOps EC2 with the AWS CLI (D1)

The control server is the only resource not built by Terraform. The script is safe to read (no secrets) and **safe to re-run**: each step checks whether the resource already exists.

```bash
./scripts/create-devops-ec2.sh
```

| Resource | Details |
|---|---|
| Key pair | `expense-tracker-devops-key` (ed25519); private key saved to `~/.ssh/` with `chmod 400`, never committed |
| Security group | `expense-tracker-devops-sg` in the default VPC; 22, 8080, 3000, 9090 from the admin IP (`/32`) only |
| IAM role + profile | `expense-tracker-devops-role` / `expense-tracker-devops-profile`, so Jenkins runs Terraform with **no access keys** on the server |
| AMI | Latest Ubuntu 24.04 looked up from the Canonical SSM parameter |
| EC2 instance | `expense-tracker-devops`, `t3.medium`, 20 GB gp3 root volume |
| Tags | `Project=expense-tracker`, `Env=devops`, `Owner=talha` |

The script ends by printing the **instance ID**, **public IP** and the SSH command.

After the instance was created, port 8080 was also opened to GitHub's published webhook IPv4 ranges (from `https://api.github.com/meta`, `hooks` list) with an AWS CLI loop, so webhooks reach Jenkins while everything else stays restricted to the admin IP.

**Verify (RFP acceptance check)**

```bash
aws ec2 describe-instances \
  --filters Name=tag:Project,Values=expense-tracker \
  --query "Reservations[].Instances[].[InstanceId,State.Name,PublicIpAddress]" \
  --output table
```

---

## Step 2: Configure tooling with Ansible (D3)

All configuration is in [expense-tracker-ansible](https://github.com/mtalhaleo2002/expense-tracker-ansible). One playbook configures the DevOps EC2 and both app servers (app servers are reached through the DevOps EC2 as an SSH jump host).

```bash
ansible-playbook site.yml --ask-vault-pass
```

| Role | Applied to | Result |
|---|---|---|
| `common` | DevOps | Java 21, Git, AWS CLI v2, Terraform |
| `jenkins` | DevOps | Jenkins service with plugins installed by the plugin manager |
| `prometheus` | DevOps | Prometheus service, scrape config and alert rules from templates |
| `grafana` | DevOps | Grafana service, Prometheus data source provisioned, admin password from Vault |
| `node_exporter` | All 3 servers | Metrics on port 9100 |
| `nginx` | Frontend | Site `expense-frontend`, `/api/` proxy to the backend |
| `nodejs` | DevOps, Backend | Node.js 22; on the backend also `/opt/expense-backend` and the `expense-backend` systemd unit |

| Service | URL |
|---|---|
| Jenkins | `http://<DEVOPS_PUBLIC_IP>:8080` |
| Prometheus | `http://<DEVOPS_PUBLIC_IP>:9090` |
| Grafana | `http://<DEVOPS_PUBLIC_IP>:3000` |

A second run of the playbook reports `changed=0`.

---

## Step 3: Terraform DEV environment (D2)

```
modules/vpc               VPC, 2 public + 2 private subnets in 2 AZs, IGW, route tables
modules/security-groups   frontend, backend and rds SGs (chained as in the table above)
modules/ec2               one module, called twice (frontend and backend)
modules/rds               DB subnet group + PostgreSQL instance
envs/dev                  wires the modules together for DEV
envs/prd                  empty placeholder for phase 2
```

| Setting | Value |
|---|---|
| Terraform backend | S3 bucket `expense-tracker-tfstate-<ACCOUNT_ID>`, key `dev/terraform.tfstate`, `encrypt = true`, `use_lockfile = true` (S3 native locking) |
| Provider | `hashicorp/aws ~> 5.0`, region `ap-south-1`; Terraform version pinned |
| EC2 | Ubuntu 24.04 (Canonical AMI data source), `t3.micro`, 20 GB gp3, key `expense-tracker-devops-key` |
| RDS | PostgreSQL 16, `db.t3.micro`, single-AZ, 20 GB, database `expense_tracker`, user `expense_admin`, `publicly_accessible = false`, `skip_final_snapshot = true` |
| Resources | 19 |

Run locally (the normal path is the Jenkins pipeline):

```bash
cd envs/dev
export TF_VAR_db_password=...        # never stored in a file
terraform init
terraform fmt -check -recursive
terraform validate
terraform plan -var-file=dev.tfvars -out=tfplan
terraform apply tfplan
terraform output
```

**Outputs consumed by the app pipelines and Ansible**

| Output | Used by |
|---|---|
| `frontend_public_ip` | Frontend deploy target, `VITE_API_URL`, smoke test, Ansible inventory |
| `backend_public_ip` | Ansible inventory |
| `backend_private_ip` | Nginx `/api/` proxy target (Ansible `group_vars/frontend.yml`), Prometheus target |
| `rds_endpoint` | Backend `DB_HOST` |

**Acceptance:** a second `terraform plan` after apply shows *No changes*, and RDS has no public endpoint access.

---

## Step 4: Jenkins pipelines (D4)

All three jobs use **Pipeline from SCM** with the trigger **GitHub hook trigger for GITScm polling**. Each repo has a webhook to `http://<DEVOPS_PUBLIC_IP>:8080/github-webhook/` (content type JSON, push events only). Every pipeline has a `post` block that reports success or failure.

### D4.1 Terraform pipeline (this repo)

| Stage | What happens |
|---|---|
| Init | `terraform init` with the S3 backend |
| Validate | `terraform fmt -check`, `terraform validate` |
| Plan | `terraform plan -var-file=dev.tfvars -out=tfplan` (adds `-destroy` when `DESTROY` is ticked); `terraform show` writes `plan.txt`, archived as an artifact |
| Approval | Manual `input` step on **every** run, so a push never changes infrastructure without a human |
| Apply | `terraform apply tfplan` |
| Outputs | `terraform output` saved to `outputs.txt` and archived (skipped on destroy) |
| post | Success/failure message, workspace cleaned with `deleteDir()` |

- **Destroy option:** boolean parameter `DESTROY` (default `false`) runs a destroy plan behind the same approval.
- `TF_VAR_db_password` comes from the Jenkins credential `dev-db-password`.
- The binary `tfplan` is **not** archived because it contains the DB password in clear text; the readable `plan.txt` is archived instead.
- `disableConcurrentBuilds()` prevents two applies at the same time.

### D4.2 Frontend pipeline and D4.3 Backend pipeline

| Frontend | Backend |
|---|---|
| Install & Lint (`npm ci`, `npm run lint`) | Install & Test (`npm ci`, `npm test`) |
| Build with `VITE_API_URL`, archive `dist` | Package with `git archive`, archive `backend.tgz` |
| Deploy: `rsync --delete` to `/var/www/expense-frontend`, reload Nginx | Deploy over SSH, write `.env` from Jenkins credentials, restart `expense-backend` (migration runs on start) |
| Smoke test: `curl /` and `/api/summary` end-to-end | Smoke test: `curl /health` with retries |

Details are in each app repo's README.

---

## Monitoring and alerting (D5)

| Scrape job | Target |
|---|---|
| `prometheus` | Prometheus itself, `localhost:9090` |
| node_exporter | DevOps EC2, frontend EC2, backend EC2 on `:9100` (generated from the Ansible inventory, each with an `instance` label) |

- **Dashboard:** Node Exporter Full (Grafana ID 1860) showing CPU, memory, disk and network per server; JSON exported to `dashboards/node-exporter-full.json` in the ansible repo.
- **Alert rules** (Prometheus, `alerts.yml`):
  - `InstanceDown`: a node_exporter target stops responding
  - `HighCPU`: CPU above 80% for 5 minutes
- **Acceptance test (done):** stopping `prometheus-node-exporter` on the frontend EC2 turned its target **DOWN** and `InstanceDown` went to **FIRING**; starting it again resolved the alert.

---

## Variables and credentials

Names only. **No values are stored in Git.**

**Terraform variables** (`envs/dev/variables.tf`, values in `dev.tfvars`)

| Name | Description | Source |
|---|---|---|
| `ssh_cidr` | DevOps EC2 IP (`/32`) allowed to SSH and scrape | `dev.tfvars` |
| `key_name` | EC2 key pair name | `dev.tfvars` |
| `db_password` | RDS master password | `TF_VAR_db_password` from Jenkins credential `dev-db-password` |
| other inputs | project/env names, CIDRs, instance and DB sizes | `dev.tfvars` / defaults |

**Jenkins credentials (Global)**

| Credential ID | Type | Used by |
|---|---|---|
| `dev-db-password` | Secret text | Infra pipeline (`TF_VAR_db_password`), backend pipeline (`DB_PASSWORD`) |
| `dev-db-user` | Secret text | Backend pipeline (`DB_USER`) |
| `dev-ec2-ssh-key` | SSH username with private key (user `ubuntu`) | Frontend and backend pipelines |

AWS access for Jenkins comes from the **EC2 instance role**. There are no AWS access keys on the server.

**Ansible secrets:** the Grafana admin password lives in `group_vars/devops/vault.yml`, encrypted with Ansible Vault.

---

## Security

- No AWS keys, DB passwords, `.pem` files or admin passwords in any repository (`git log -p | grep -i password` is clean).
- Port 22 is never open to `0.0.0.0/0`: only the admin IP (DevOps EC2) and the DevOps SG (app servers).
- Jenkins, Grafana and Prometheus are reachable only from the admin IP; 8080 additionally accepts GitHub webhook ranges.
- The backend API is not exposed to the internet: only the frontend SG can reach port 5000.
- RDS sits in private subnets, `publicly_accessible = false`, accepts only the backend SG, and connections use TLS.
- Terraform state is encrypted in S3 with locking; the plan file containing the DB password is never archived.
- Server `.env` for the backend is written at deploy time with `chmod 600`.
- Grafana default `admin/admin` password is replaced by a Vault-encrypted value.
- Trade-off for DEV: the DevOps role uses broad permissions so Terraform can create VPC, EC2, RDS and S3 resources. For PRD it should be scoped to a least-privilege policy.

## Cost control

| Resource | Size | Notes |
|---|---|---|
| DevOps EC2 | `t3.medium` | Jenkins + Prometheus + Grafana need ~4 GB RAM |
| Frontend / backend EC2 | `t3.micro` | Smallest size |
| RDS | `db.t3.micro`, single-AZ, 20 GB | `skip_final_snapshot = true` for DEV |
| NAT Gateway | none | Avoided to keep cost near zero |

- AWS Budget alert of **USD 10/month** is active.
- Every resource is tagged (`Project=expense-tracker`, `Env`, `Owner`) so it can be found and cleaned up.

## Teardown

Required within 24 hours of the hackathon unless the instructor asks to keep the environment.

1. **DEV environment:** run the Terraform pipeline with `DESTROY = true` and approve.
2. **DevOps EC2 and its resources** (AWS CLI):

```bash
aws ec2 terminate-instances --instance-ids <DEVOPS_INSTANCE_ID>
aws ec2 wait instance-terminated --instance-ids <DEVOPS_INSTANCE_ID>
aws ec2 delete-security-group --group-name expense-tracker-devops-sg
aws ec2 delete-key-pair --key-name expense-tracker-devops-key
aws iam remove-role-from-instance-profile --instance-profile-name expense-tracker-devops-profile --role-name expense-tracker-devops-role
aws iam delete-instance-profile --instance-profile-name expense-tracker-devops-profile
aws iam detach-role-policy --role-name expense-tracker-devops-role --policy-arn arn:aws:iam::aws:policy/AdministratorAccess
aws iam delete-role --role-name expense-tracker-devops-role
```

3. **State bucket:** empty and delete `expense-tracker-tfstate-<ACCOUNT_ID>` last, after the destroy succeeds (or keep it for phase 2).
4. **Verify nothing is left:**

```bash
aws resourcegroupstaggingapi get-resources \
  --tag-filters Key=Project,Values=expense-tracker \
  --query "ResourceTagMappingList[].ResourceARN"
```

---

## Screenshot gallery

All images are in `docs/screenshots/`.

| D1: DevOps EC2 script output | D1: Instance found by tag |
|---|---|
| ![Script output](docs/screenshots/01-devops-script-output.png) | ![describe-instances](docs/screenshots/02-devops-describe-instances.png) |

| D3: Ansible rerun, changed=0 | D3: Jenkins dashboard |
|---|---|
| ![Ansible idempotent](docs/screenshots/03-ansible-idempotent.png) | ![Jenkins](docs/screenshots/04-jenkins-dashboard.png) |

| D2: terraform output | D4.1: Infra pipeline green (with approval) |
|---|---|
| ![terraform output](docs/screenshots/05-terraform-output.png) | ![Infra pipeline](docs/screenshots/06-pipeline-infra.png) |

| D4.2: Frontend pipeline green | D4.3: Backend pipeline green |
|---|---|
| ![Frontend pipeline](docs/screenshots/07-pipeline-frontend.png) | ![Backend pipeline](docs/screenshots/08-pipeline-backend.png) |

| D4: GitHub webhook delivered | D5: Prometheus targets all UP |
|---|---|
| ![Webhook](docs/screenshots/09-github-webhook.png) | ![Prometheus targets](docs/screenshots/10-prometheus-targets.png) |

| D5: Grafana dashboard | D5: InstanceDown alert firing |
|---|---|
| ![Grafana](docs/screenshots/11-grafana-dashboard.png) | ![Alert](docs/screenshots/12-alert-firing.png) |

| Live app on AWS | RDS private (no public access) |
|---|---|
| ![Live app](docs/screenshots/13-live-app.png) | ![RDS](docs/screenshots/14-rds-private.png) |

| D2: plan after apply shows no changes | D5: Target DOWN during alert test |
|---|---|
| ![No changes](docs/screenshots/15-terraform-no-changes.png) | ![Target down](docs/screenshots/16-target-down.png) |

---

## Demo script (3 minutes)

Follows section 8 of the RFP.

**1. Architecture and running resources (0:00 to 0:30)**
- Show `docs/architecture.png`: DevOps EC2 with Jenkins/Prometheus/Grafana, VPC with frontend and backend EC2, private RDS.
- Run the `aws ec2 describe-instances --filters Name=tag:Project,Values=expense-tracker` command to show the running servers.

**2. Push a change, pipeline deploys it (0:30 to 2:00)**
- Make a small visible change in the frontend (for example the subtitle text in `App.jsx`), then `git commit` and `git push`.
- In Jenkins, show the frontend job starting by itself (webhook), then the stages: lint, build, deploy, smoke test.
- When it turns green, refresh `http://<FRONTEND_PUBLIC_IP>` and show the change. Add an expense to show frontend → backend → RDS working.

**3. Monitoring and alert (2:00 to 3:00)**
- Open the Grafana dashboard: CPU, memory, disk, network for the three servers.
- On the frontend EC2 run `sudo systemctl stop prometheus-node-exporter`.
- In Prometheus show the target going **DOWN** and the `InstanceDown` alert going **FIRING**.
- Start it again with `sudo systemctl start prometheus-node-exporter` and close.

---

## Roadmap: PRD on EKS

Phase 2 will fill `envs/prd/`, reusing the `vpc` and `rds` modules and adding an `eks` module. Both apps will be containerised and pushed to Amazon ECR, pipelines will gain a `dev`/`prd` parameter with a promotion gate, and Prometheus/Grafana will be extended to scrape the cluster. Modules are already environment-agnostic and state is stored per environment (`dev/terraform.tfstate`), which keeps this change small.
