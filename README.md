# CloudScale: Infrastructure as Code with Terraform and Azure ACI

**Course:** Cloud Computing & DevOps Engineering, Project 2
**Instructor:** M.Sc. Abdelhakim Rashid

**Repository:** https://github.com/sanad4427-eng/cloudscale-project2

**Live app:** http://sanad-zubair-proj2.germanywestcentral.azurecontainer.io

**Docker image:** [`alzubairalojali/cloudscale-app:v1`](https://hub.docker.com/r/alzubairalojali/cloudscale-app)

## Team

| Name | Student ID | GitHub | Main work |
|---|---|---|---|
| Sanad Hewadi | 4427 | [@sanad4427-eng](https://github.com/sanad4427-eng) | Terraform, remote state, GitHub Actions pipeline, approval gate |
| Alzubair Alojali | 4426 | [@alzubair-alojali](https://github.com/alzubair-alojali) | Web app, Dockerfile, Docker Hub image, deployment PR, documentation |

## Project description

CloudScale is a growing startup that needs to run a new containerized web application on Azure.
As the DevOps engineers we:

1. Built a Docker image for the CloudScale web page (`nginx:alpine` serving `index.html` on port 80).
2. Pushed the image to a public Docker Hub repository.
3. Wrote Terraform code that provisions a Resource Group and an **Azure Container Instance (ACI)** with a public IP and a DNS label. ACI is serverless, so there is no virtual machine to manage.
4. Stored the Terraform state remotely in an Azure Storage Account.
5. Automated everything with **GitHub Actions**: `terraform plan` on every pull request to `main`, and `terraform apply` on every push to `main`.
6. Added a **manual approval gate**: the apply job runs in the `production` environment and waits until a reviewer approves it.

## Architecture

```mermaid
flowchart TB
    dev["Developer<br/>(VS Code + Docker Desktop)"]

    subgraph hub["Docker Hub (public)"]
        img["alzubairalojali/cloudscale-app:v1<br/>nginx:alpine + index.html, port 80"]
    end

    subgraph gh["GitHub: sanad4427-eng/cloudscale-project2"]
        repo["Code<br/>Dockerfile, index.html,<br/>providers.tf, main.tf,<br/>variables.tf, outputs.tf"]
        secrets["Repository secrets<br/>ARM_CLIENT_ID, ARM_CLIENT_SECRET,<br/>ARM_TENANT_ID, ARM_SUBSCRIPTION_ID"]
        subgraph wf["GitHub Actions: terraform.yml"]
            plan["Job: Terraform Plan<br/>on pull_request to main<br/>init, validate, plan"]
            gate{{"production environment<br/>manual approval"}}
            apply["Job: Terraform Apply<br/>on push to main<br/>init, apply"]
        end
    end

    subgraph azure["Microsoft Azure (subscription)"]
        sp["Service Principal<br/>role: Contributor"]
        subgraph staterg["terraform-state-rg"]
            sa[("Storage account tfstatesanad1148<br/>container: tfstate<br/>blob: cloudscale-project2.tfstate")]
        end
        subgraph rg["sanad-zubair-proj2-aci-rg (germanywestcentral)"]
            aci["Container Instance<br/>sanad-zubair-proj2-aci<br/>Linux, 0.5 vCPU, 1 GB<br/>public IP + DNS label sanad-zubair-proj2"]
        end
    end

    user(["User browser"])

    dev -- "docker build / docker push" --> img
    dev -- "git push branch + pull request" --> repo
    repo --> plan
    repo -- "merge to main" --> gate --> apply
    secrets -. "ARM_* env vars" .-> plan
    secrets -. "ARM_* env vars" .-> apply
    plan -- "authenticate" --> sp
    apply -- "authenticate" --> sp
    plan <-->|"read state + lock"| sa
    apply <-->|"read/write state + lock"| sa
    apply -- "create / update" --> rg
    aci -- "pull image" --> img
    user -- "HTTP :80<br/>sanad-zubair-proj2.germanywestcentral.azurecontainer.io" --> aci
```

All Azure resources created by Terraform carry these tags:

| Tag | Value |
|---|---|
| `Project` | `Project2` |
| `Environment` | `production` |
| `StudentName` | `sanad-zubair` |

## Repository structure

| File | Purpose |
|---|---|
| `index.html` | The CloudScale web page, shows a message with our names |
| `Dockerfile` | Builds the app image from `nginx:alpine`, exposes port 80 |
| `.dockerignore` | Sends only `index.html` to the Docker build |
| `providers.tf` | Terraform and `azurerm` provider versions, remote backend in Azure Storage |
| `main.tf` | Resource Group, Container Instance and the common tags |
| `variables.tf` | 4 variables: `student_name`, `location`, `docker_image`, `dns_label` |
| `outputs.tf` | 4 outputs: `resource_group_name`, `public_ip`, `fqdn`, `app_url` |
| `.gitignore` | Keeps `.terraform/`, `*.tfstate`, `*.tfstate.*`, `crash.log`, `terraform.tfvars` out of Git |
| `.github/workflows/terraform.yml` | CI/CD pipeline: plan on PR, apply on push after approval |

## Docker: build and push the image

Prerequisites: Docker Desktop and a Docker Hub account.

```bash
# 1. Log in to Docker Hub
docker login

# 2. Build the image (ACI runs linux/amd64)
docker build --platform linux/amd64 -t alzubairalojali/cloudscale-app:v1 .

# 3. Test it locally, then open http://localhost:8080
docker run -d --name cloudscale-test -p 8080:80 alzubairalojali/cloudscale-app:v1
docker rm -f cloudscale-test

# 4. Push the image to Docker Hub (public repository)
docker push alzubairalojali/cloudscale-app:v1
```

To release a new version, build and push a new tag (for example `v2`) and change the `docker_image` default in `variables.tf` in a pull request.

## Terraform setup

Prerequisites: Terraform >= 1.0, Azure CLI, and an Azure subscription (Azure for Students).

### 1. Remote state backend (one time)

The state is stored in Azure Storage so that the pipeline and the team share it and it is locked during runs.

```bash
az login
az group create --name terraform-state-rg --location germanywestcentral
az storage account create --name tfstatesanad1148 --resource-group terraform-state-rg \
  --location germanywestcentral --sku Standard_LRS
az storage container create --name tfstate --account-name tfstatesanad1148
```

`providers.tf` points the `azurerm` backend at this storage account (`key = "cloudscale-project2.tfstate"`).

### 2. Service principal for GitHub Actions (one time)

```bash
az ad sp create-for-rbac --name "github-actions-cloudscale" --role Contributor \
  --scopes /subscriptions/<SUBSCRIPTION_ID>
```

The output gives `appId`, `password` and `tenant`. They are saved as repository secrets (see below) and never written in any file.

### 3. Init, plan and apply

```bash
terraform init       # downloads the azurerm provider and connects to the remote backend
terraform fmt        # formats the code
terraform validate   # checks the syntax
terraform plan       # shows what will be created or changed
terraform apply      # creates the Resource Group and the Container Instance
terraform output     # prints resource_group_name, public_ip, fqdn, app_url
```

Variables can be overridden without changing the code, for example:

```bash
terraform plan -var="docker_image=alzubairalojali/cloudscale-app:v2"
```

After the first run, all changes go through GitHub Actions. Nobody runs `apply` from a laptop.

## GitHub Actions workflow

File: [`.github/workflows/terraform.yml`](.github/workflows/terraform.yml)

| Trigger | Job | Steps | Approval |
|---|---|---|---|
| `pull_request` to `main` | **Terraform Plan** | checkout, setup-terraform, `terraform init`, `terraform validate`, `terraform plan` | No |
| `push` to `main` (a merged PR) | **Terraform Apply** | checkout, setup-terraform, `terraform init`, `terraform apply -auto-approve` | Yes, `production` environment |

How it works:

- **Plan on every pull request.** Each PR to `main` shows the exact infrastructure change in the job log before anyone merges.
- **Apply on every push to `main`.** When the PR is merged, the apply job starts.
- **Manual approval.** The apply job uses `environment: production`. The environment has a required reviewer, so the job pauses with "Waiting for review" until the reviewer clicks **Approve and deploy**. Only then does `terraform apply` run. `-auto-approve` only skips Terraform's own prompt; the GitHub approval is the real gate.
- **GitHub Secrets for Azure authentication.** `ARM_CLIENT_ID`, `ARM_CLIENT_SECRET`, `ARM_TENANT_ID` and `ARM_SUBSCRIPTION_ID` are repository secrets. The workflow passes them as environment variables, and the `azurerm` provider and backend read them to log in as the service principal.
- **Least privilege for the token.** `permissions: contents: read`.

Team rules: nobody pushes to `main` directly. Every change goes through a branch (`feature/...`, `docs/...`) and a pull request.
