# EasyDeploy - Automated Application Deployment and Monitoring

EasyDeploy is a learning-focused DevOps/DevSecOps project that builds, scans, publishes, deploys, and monitors a containerized Flask application on AWS. Terraform manages cloud infrastructure, Jenkins orchestrates CI/CD, Trivy enforces a container vulnerability gate, Amazon ECR stores versioned images, and Ansible deploys approved images to EC2 with a health check and rollback path.

> **Implementation status:** The core CI/CD flow, ECR-to-EC2 deployment, Prometheus/Grafana application monitoring, and a deliberate rollback test have been completed and verified. See [Verified implementation](#verified-implementation) and [Known limitations](#known-limitations) for the exact scope. This project does not currently configure a GitHub webhook, HTTPS/TLS, or host-level metrics collection.

## Contents

- [Overview](#overview)
- [Architecture](#architecture)
- [Technology stack](#technology-stack)
- [Verified implementation](#verified-implementation)
- [CI/CD workflow](#cicd-workflow)
- [Repository layout](#repository-layout)
- [Prerequisites](#prerequisites)
- [Local development](#local-development)
- [AWS configuration and Terraform](#aws-configuration-and-terraform)
- [Ansible deployment](#ansible-deployment)
- [Jenkins setup and execution](#jenkins-setup-and-execution)
- [Monitoring](#monitoring)
- [Security design](#security-design)
- [Rollback behavior](#rollback-behavior)
- [Troubleshooting](#troubleshooting)
- [Known limitations](#known-limitations)
- [Future improvements](#future-improvements)

## Overview

A typical manual deployment requires developers to test code, build a container, publish it, connect to a server, update the application, and verify that the new release works. EasyDeploy automates these repetitive steps and keeps the image tag tied to the source commit and Jenkins build.

The project uses a small Flask application with `/`, `/health`, and `/metrics` endpoints. Nginx is the public HTTP entry point and proxies requests to the Flask/Gunicorn container. Prometheus scrapes the application metrics endpoint, while Grafana presents an application observability dashboard.

Terraform provisions the AWS resources separately from application releases. Jenkins runs the CI/CD pipeline. After the image passes tests and the Trivy policy, Jenkins publishes it to ECR and invokes the Ansible deployment playbook over SSH.

## Architecture

```mermaid
flowchart TD
    Dev[Developer] -->|Push source| GitHub[GitHub repository]
    GitHub -->|Manual Jenkins job checkout| Jenkins[Jenkins on local WSL]
    Jenkins --> Tests[Unit tests]
    Tests --> Build[Build Docker image]
    Build --> Trivy{Trivy HIGH/CRITICAL gate}
    Trivy -->|Pass| ECR[Amazon ECR]
    Trivy -->|Fail| Stop[Stop pipeline]
    ECR -->|Pull image| EC2[EC2 application host]
    Jenkins -->|SSH + Ansible| EC2
    subgraph Runtime[EC2 Docker Compose runtime]
        Nginx[Nginx :80] --> Flask[Flask / Gunicorn :5000]
        Prom[Prometheus :9090 localhost only]
        Grafana[Grafana :3000 localhost only]
        Flask -->|/metrics| Prom
        Prom --> Grafana
    end
    EC2 --> Runtime
    Flask --> Health{Health check}
    Health -->|HTTP 200| Success[Deployment verified]
    Health -->|Failure| Rollback[Restore previous image]
    Rollback --> Health
    Terraform[Terraform] -.->|Provision and manage| EC2
    Terraform -.->|Provision| ECR
```

**Release path:** GitHub → Jenkins checkout/tests/build → Trivy scan → ECR push → Ansible over SSH → EC2 pulls image → Docker Compose updates the app → `/health` verification. If deployment operations fail, the Ansible playbook attempts to restore the previous local image and verifies its health.

Terraform is run as an infrastructure-management activity; it is not run for every application deployment.

## Technology stack

| Technology | Role in EasyDeploy |
|---|---|
| Python / Flask | Sample web application and health/metrics endpoints |
| pytest | Automated application tests |
| Docker / Docker Compose | Container build and multi-service runtime |
| Nginx | HTTP reverse proxy to the Flask application |
| Jenkins | CI/CD pipeline orchestration |
| Trivy | Container image vulnerability scanning gate |
| Amazon ECR | Private registry for tagged application images |
| Amazon EC2 | Application and monitoring host |
| Terraform | AWS infrastructure as code |
| Ansible | EC2 configuration, deployment, health check, rollback |
| Prometheus | Application metrics collection |
| Grafana | Observability dashboard |

## Verified implementation

The following behaviors have been exercised in the project environment:

- Jenkins completed the pipeline stages: Checkout, Unit Tests, Build Docker Image, Trivy Security Gate, Push to Amazon ECR, and Deploy to EC2.
- The deployed image was confirmed on EC2 with a tag in the form `git-<12-character-commit>-build-<build-number>`.
- The application health endpoint returned HTTP 200 and `{"application":"EasyDeploy","status":"healthy"}` after deployment.
- The Prometheus target `app:5000` reported `up`, and Prometheus returned `up{job="easydeploy"} = 1`.
- The Flask `/metrics` endpoint exposed `flask_http_request_total` and `flask_http_request_duration_seconds` metrics.
- Grafana health returned a healthy database response, and the EasyDeploy dashboard displayed data when opened with a current time range.
- A deliberate deployment attempt with a nonexistent ECR tag caused the expected pull failure; the Ansible rescue path restored the previous image and its health check passed.
- Terraform plan validation confirmed the existing infrastructure matched the configuration after the SSH source CIDR was updated. No EC2 replacement was applied.

These are environment-specific verification results, not a guarantee that a fresh AWS account has already been provisioned.

## CI/CD workflow

The root `Jenkinsfile` defines these stages:

1. **Checkout** — checks out the configured GitHub branch and derives the 12-character Git commit identifier.
2. **Unit Tests** — creates an isolated Python virtual environment, installs development requirements, and runs pytest.
3. **Build Docker Image** — builds a `linux/amd64` image using Docker Buildx.
4. **Trivy Security Gate** — scans the image with `--severity HIGH,CRITICAL --exit-code 1`. Findings at the configured severity threshold stop the pipeline.
5. **Push to Amazon ECR** — authenticates using the Jenkins `aws-ecr-credentials` credential and pushes the versioned image.
6. **Deploy to EC2** — uses the Jenkins `easydeploy-ec2-ssh` SSH credential, creates a temporary Ansible inventory for the supplied `DEPLOY_HOST`, and runs `ansible/playbooks/deploy-ecr.yml` with the exact image URI produced by that build.

Image tag format:

```text
git-<12-character-commit-sha>-build-<jenkins-build-number>
```

The pipeline uses Jenkins credentials; access keys and private SSH keys must not be placed in the Jenkinsfile or repository.

### Triggering the pipeline

The Jenkins controller is currently run locally in WSL/Docker Desktop and is accessed at `http://localhost:8081`. Open the `EasyDeploy-CI` job and select **Build with Parameters**. Set `DEPLOY_HOST` to the current public IPv4 address of the EC2 instance, then start the build.

> A GitHub webhook is **not configured**. A repository push does not currently trigger Jenkins automatically; the job is started manually from the Jenkins UI.

## Repository layout

```text
Build2Cloud/
├── app/                         # Flask application, requirements, tests
├── docker/
│   ├── Dockerfile               # Multi-stage application image build
│   ├── entrypoint.sh            # Container startup / Prometheus multiprocess setup
│   ├── gunicorn.conf.py         # Gunicorn configuration
│   └── nginx/                   # Nginx reverse-proxy configuration
├── terraform/
│   ├── main.tf                  # Terraform/AWS provider configuration
│   ├── variables.tf             # Region, instance, key pair, SSH CIDR variables
│   ├── ec2.tf                   # Ubuntu EC2 instance and data sources
│   ├── security_group.tf        # SSH, HTTP and HTTPS ingress rules
│   ├── ecr.tf                   # ECR repository and lifecycle policy
│   ├── iam.tf                   # EC2 role, ECR pull policy and instance profile
│   └── outputs.tf               # Instance and ECR outputs
├── ansible/
│   ├── inventory/hosts.ini      # Local-only inventory; ignored by Git
│   └── playbooks/
│       ├── setup.yml            # EC2 Docker/runtime setup
│       ├── deploy.yml           # Archive-based deployment playbook
│       └── deploy-ecr.yml       # ECR image deployment with health/rollback
├── jenkins/
│   └── Dockerfile               # Jenkins image with Docker, Trivy, AWS CLI, Ansible
├── monitoring/
│   ├── prometheus/              # Prometheus scrape configuration
│   └── grafana/                 # Datasource, dashboard provisioning and dashboard JSON
├── compose.yaml                 # Local multi-service Compose stack
├── compose.aws.yaml             # AWS port-binding overrides
├── compose.ecr.yaml             # ECR image override used by Ansible
├── compose.jenkins.yaml         # Local Jenkins controller service
├── Jenkinsfile                  # CI/CD pipeline
└── README.md
```

## Prerequisites

For the documented workflow, prepare:

- Windows 11 with Ubuntu WSL2 (or a compatible Linux host).
- Git and access to the GitHub repository.
- Docker Desktop with WSL integration, Docker CLI, Compose and Buildx.
- Python 3 and a virtual environment for local tests.
- Terraform CLI and an authenticated AWS CLI profile.
- Ansible on the WSL host.
- An AWS account with permission to manage the Terraform resources and ECR repository.
- An EC2 key pair and a matching local private key.
- A Jenkins controller with the pipeline, Git, Credentials Binding and SSH Agent plugins.

Versions and package details may change. Use the versions installed in the environment being configured and review official release documentation when upgrading tools.

## Local development

From the repository root:

```bash
python3 -m venv .venv
source .venv/bin/activate
pip install -r app/requirements-dev.txt
PYTHONPATH="$PWD" python -m pytest -q app/tests
```

Start the local application and monitoring stack:

```bash
docker compose up -d --build
```

Typical local endpoints:

| Service | URL |
|---|---|
| Application through Nginx | `http://localhost:8080/` |
| Application health | `http://localhost:8080/health` |
| Prometheus | `http://localhost:9090` |
| Grafana | `http://localhost:3000` |

Stop the local stack with:

```bash
docker compose down
```

To retain Grafana's persistent data, do not add `-v` unless you intentionally want to remove named volumes.

## AWS configuration and Terraform

### Configure local-only values

Create `terraform/terraform.tfvars` locally. This file is ignored by Git and must not be committed. Example values (replace placeholders with your own existing AWS key-pair name and current public IPv4 address):

```hcl
aws_region       = "ap-southeast-2"
project_name     = "EasyDeploy"
environment      = "dev"
instance_type    = "t3.micro"
key_pair_name    = "<your-existing-ec2-key-pair-name>"
ssh_allowed_cidr = "<your-current-public-ip>/32"
```

The SSH CIDR should be restricted to the administrator's current public IPv4 address with `/32`; do not use `0.0.0.0/0` for SSH.

Authenticate the AWS CLI using your configured profile. For example:

```bash
aws sts get-caller-identity --profile <your-aws-profile>
```

Confirm the account and region are correct before running Terraform. The Terraform AWS provider reads the standard AWS environment/profile configuration; pass the intended profile with `AWS_PROFILE` when needed.

### Validate and review

Run from the repository root:

```bash
terraform -chdir=terraform init
terraform -chdir=terraform fmt -check
terraform -chdir=terraform validate
AWS_PROFILE=<your-aws-profile> terraform -chdir=terraform plan
```

Review the complete plan before approving any infrastructure changes. In particular, check whether the plan proposes replacing or destroying an existing EC2 instance. Do not apply a plan that contains an unexpected replacement or destruction.

Apply only after reviewing the plan and confirming the target AWS account:

```bash
AWS_PROFILE=<your-aws-profile> terraform -chdir=terraform apply
```

The EC2 resource currently has `lifecycle { ignore_changes = [ami] }` to avoid replacing the existing instance simply because the latest Ubuntu AMI data source changes. Plan an AMI upgrade deliberately rather than removing this protection casually.

Useful outputs:

```bash
terraform -chdir=terraform output -raw public_ip
terraform -chdir=terraform output -raw ecr_repository_url
```

Terraform state, `.tfvars`, credentials, and private keys are local/private artifacts and must stay out of Git.

## Ansible deployment

The private inventory file `ansible/inventory/hosts.ini` is created locally and ignored by Git. A typical inventory entry is:

```ini
[easydeploy]
ec2-server ansible_host=<EC2_PUBLIC_IP> ansible_user=ubuntu ansible_ssh_private_key_file=~/.ssh/easydeploy-ec2
```

Test connectivity:

```bash
ansible easydeploy -i ansible/inventory/hosts.ini -m ping
```

The ECR deployment playbook expects the EC2 host to have been prepared with Docker Compose and to contain the deployment files under `/opt/easydeploy`.

Deploy a specific image already published to ECR:

```bash
ansible-playbook \
  -i ansible/inventory/hosts.ini \
  ansible/playbooks/deploy-ecr.yml \
  -e "easydeploy_image=<ECR_REPOSITORY_URI>:<EXISTING_IMAGE_TAG>"
```

The image URI must be a tag in the configured EasyDeploy ECR repository using the expected `git-...` tag format. The EC2 instance role supplies ECR pull permissions; no long-lived AWS access key should be stored on the instance.

## Jenkins setup and execution

The local Jenkins controller is defined by `compose.jenkins.yaml` and the custom image in `jenkins/Dockerfile`. It is bound locally at `http://localhost:8081`; keep this controller local-only unless you separately configure a secure, authenticated remote-access design.

Configure the following Jenkins credentials (IDs are referenced by the Jenkinsfile):

| Credential ID | Jenkins kind | Purpose |
|---|---|---|
| `aws-ecr-credentials` | Username with password | AWS identity used by Jenkins to authenticate and push to ECR |
| `easydeploy-ec2-ssh` | SSH Username with private key | SSH access to EC2; username is `ubuntu` |

Do not paste credential contents into source code, build parameters, console output, or this README.

The Jenkins job should be configured as a Pipeline from SCM pointing at this repository's `main` branch and the root `Jenkinsfile`. Run **Build with Parameters** and supply `DEPLOY_HOST` as the EC2 instance's current public IPv4 address. Jenkins derives the image tag from the checked-out commit and build number, then passes that exact URI to Ansible.

The Jenkins controller has Docker socket access in this local development arrangement. Access to the controller and the host Docker daemon should therefore be restricted to trusted administrators and trusted pipeline code.

## Monitoring

Prometheus scrapes the Flask application's `/metrics` endpoint at `app:5000` on the Compose network. The instrumented metrics include:

- `flask_http_request_total` — HTTP request counter, with method and status labels.
- `flask_http_request_duration_seconds` — request-duration histogram, including bucket, sum and count series.

The provisioned Grafana dashboard displays five application-focused panels:

1. Total Requests
2. Requests per Second
3. P95 Request Latency
4. HTTP Error Rate
5. Application Health

The dashboard defaults to the last six hours and refreshes every 15 seconds. For a current view, use a rolling range such as **Last 6 hours** rather than a fixed historical date range.

On the AWS Compose configuration, Prometheus and Grafana bind to EC2 localhost rather than the public interface. Use SSH tunnels from WSL to access them:

```bash
# Grafana on local port 3001 (use another free local port if needed)
ssh -i ~/.ssh/easydeploy-ec2 -N \
  -L 3001:127.0.0.1:3000 \
  ubuntu@<EC2_PUBLIC_IP>
```

Then open `http://localhost:3001` in a browser. The Grafana credentials are those configured for the deployment; do not store them in Git.

To access Prometheus as well, use a second tunnel (choose an unused local port):

```bash
ssh -i ~/.ssh/easydeploy-ec2 -N \
  -L 9091:127.0.0.1:9090 \
  ubuntu@<EC2_PUBLIC_IP>
```

Then open `http://localhost:9091`.

## Security design

- **SSH ingress:** Terraform configures SSH ingress from `ssh_allowed_cidr`; use a single trusted IPv4 `/32` and update it if your ISP address changes.
- **EC2 ECR access:** The EC2 instance profile grants ECR authentication and pull actions limited to the EasyDeploy repository.
- **Jenkins ECR access:** Jenkins uses a dedicated credential for publishing to ECR; keep it in Jenkins Credentials and rotate it according to your security process.
- **Image security gate:** Trivy is configured to fail the pipeline for HIGH and CRITICAL findings.
- **Application container:** The application image uses a non-root runtime user and a multi-stage build.
- **Monitoring exposure:** Prometheus and Grafana bind to `127.0.0.1` on the AWS host and are reached through SSH tunnels.
- **Secrets:** Terraform variable files, Terraform state, local Ansible inventory and SSH private keys are excluded from Git.
- **Infrastructure safety:** Review Terraform plans carefully; do not apply unexpected EC2 replacements or destructive operations.

## Rollback behavior

`ansible/playbooks/deploy-ecr.yml` captures the currently running app image and tags it locally as `easydeploy:rollback` before attempting the new deployment. It obtains ECR credentials through the EC2 instance role, logs Docker into ECR, pulls the requested image, updates the application service, and checks `http://127.0.0.1/health`.

If a task in the deployment block fails, the rescue path logs out of ECR, restarts the app using `easydeploy:rollback`, and checks the previous version's health. The playbook then reports the failed deployment. A failed Ansible result can therefore be expected when a deliberate failure test successfully exercises rollback; the recovery must be verified separately by checking the running image and health endpoint.

A rollback test was performed using a deliberately nonexistent ECR tag. The image pull failed, the rescue block restored the prior image, and the rollback health check passed. After any such test, independently verify:

```bash
# On the Ansible controller (WSL), inspect the app image on EC2
ansible easydeploy -i ansible/inventory/hosts.ini -b -m shell \
  -a 'docker inspect easydeploy-app-1 | python3 -c '\''import json,sys; d=json.load(sys.stdin)[0]; print(d["Config"]["Image"], d["State"]["Status"])'\'''

ansible easydeploy -i ansible/inventory/hosts.ini -b -m shell \
  -a 'curl -fsS http://127.0.0.1/health'
```

## Troubleshooting

| Symptom | Likely cause | Check / response |
|---|---|---|
| Ansible SSH times out | Current public IP is not allowed by the EC2 security group, or the instance/network is unavailable | Compare your current public IPv4 with `ssh_allowed_cidr`; update it through Terraform after reviewing a plan |
| AWS CLI says session expired | The configured AWS login session has expired | Reauthenticate with the configured AWS login profile and verify `aws sts get-caller-identity` before Terraform operations |
| Terraform wants to replace EC2 because the AMI changed | The latest-AMI data source found a newer image | Review the `ignore_changes = [ami]` lifecycle setting and inspect the plan; do not apply an unexpected replacement |
| Ansible cannot find `compose.yaml` | The command ran from the wrong remote directory | Run Compose commands with `chdir: /opt/easydeploy` or `cd /opt/easydeploy` |
| Ansible template error around `{{.Config.Image}}` | Docker's Go template syntax was parsed by Jinja | Use `docker inspect` JSON piped to Python to print image/status fields |
| Grafana panels show no data | Dashboard time range may be fixed to old dates, or datasource/Prometheus query may be wrong | Select a rolling range (for example Last 6 hours); check Prometheus `/api/v1/targets` and query `up` |
| Local Grafana port 3000 is already in use | Another local service occupies port 3000 | Use an unused local tunnel port, e.g. `-L 3001:127.0.0.1:3000` |
| Jenkins linter returns Authentication required | The Pipeline Linter endpoint requires an authenticated Jenkins user | Use a Jenkins API token; do not disable Jenkins authentication |

## Known limitations

- **No GitHub webhook:** Jenkins is triggered manually from the local Jenkins UI. Pushes to GitHub do not automatically start a build.
- **Local Jenkins controller:** Jenkins runs in WSL/Docker Desktop and is not a public, highly available controller.
- **No HTTPS/TLS termination:** Nginx currently serves HTTP on port 80. Although the AWS security group includes an ingress rule for port 443, TLS certificates and HTTPS termination have not been configured. Do not describe the site as HTTPS-secured.
- **No host-level exporter:** Node Exporter is not installed. The current dashboard monitors application metrics and target health; it does not provide validated EC2 CPU, memory, disk, or host-network metrics.
- **No persistent deployment-history feature:** Jenkins build logs and image tags provide release traceability, but a separate deployment-history database/service has not been implemented.
- **Rollback scope:** The playbook's rollback uses the previous image retained locally on the EC2 host. It is not a blue-green deployment and does not replace database/schema rollback or backup/recovery procedures.
- **Manual public IP parameter:** The Jenkins `DEPLOY_HOST` parameter must be set to the current EC2 public IP when it changes.

## Future improvements

- Configure a secure GitHub webhook or another controlled event trigger for Jenkins.
- Configure HTTPS with managed certificates and redirect HTTP to HTTPS.
- Add Node Exporter or CloudWatch Agent for EC2 host-level telemetry.
- Add centralized logs, alerts, retention policies, and dashboards for operational incidents.
- Add an explicit deployment record/audit trail beyond Jenkins console logs and image tags.
- Improve deployment availability with blue-green or canary releases.
- Add automated backup and recovery exercises, including data persistence checks.
- Consider AWS Systems Manager Session Manager as an alternative to inbound SSH.
- Add policy-as-code and dependency/secret scanning to the CI pipeline.

## References

- [Terraform documentation](https://developer.hashicorp.com/terraform/docs)
- [Ansible documentation](https://docs.ansible.com/)
- [Jenkins documentation](https://www.jenkins.io/doc/)
- [Docker documentation](https://docs.docker.com/)
- [Amazon EC2 documentation](https://docs.aws.amazon.com/ec2/)
- [Amazon ECR documentation](https://docs.aws.amazon.com/ecr/)
- [Trivy documentation](https://trivy.dev/latest/docs/)
- [Prometheus documentation](https://prometheus.io/docs/)
- [Grafana documentation](https://grafana.com/docs/)
- [Flask documentation](https://flask.palletsprojects.com/)
- [Nginx documentation](https://nginx.org/en/docs/)
