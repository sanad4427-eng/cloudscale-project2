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

![Architecture diagram: Docker, Docker Hub, GitHub Actions, Terraform remote state and Azure Container Instance](docs/architecture.svg)

Flow:

1. The developer builds the image with Docker and pushes it to the public Docker Hub repository.
2. The developer pushes a branch and opens a pull request. GitHub Actions runs **Job 1: Terraform Plan**.
3. When the PR is merged, the push to `main` starts **Job 2: Terraform Apply**, which waits in the `production` environment for manual approval.
4. Both jobs log in to Azure as the service principal using the `ARM_*` repository secrets and keep the Terraform state in the `tfstatesanad1148` storage account.
5. The apply creates or updates the resource group `sanad-zubair-proj2-aci-rg` and the container instance `sanad-zubair-proj2-aci`.
6. ACI pulls `alzubairalojali/cloudscale-app:v1` from Docker Hub and serves it on port 80 at the public IP and DNS name.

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
| `docs/architecture.svg` | Architecture diagram used in this README |
| `screenshots/` | The 8 screenshots used in this README |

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
az ad sp create-for-rbac --name "<SP_NAME>" --role Contributor \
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

## Screenshots

| # | Screenshot | Step |
|---|---|---|
| 1 | Docker image build successful (terminal) | [Step 5](#step-5-build-and-test-the-image-locally) |
| 2 | Docker image pushed to Docker Hub | [Step 6](#step-6-push-the-image-to-docker-hub) |
| 3 | `terraform plan` output (terminal) | [Step 9](#step-9-first-deployment-from-the-terminal) |
| 4 | `terraform apply` output (terminal) | [Step 9](#step-9-first-deployment-from-the-terminal) |
| 5 | GitHub Actions: successful plan on a pull request | [Step 13](#step-13-deploy-the-app-through-a-pull-request) |
| 6 | GitHub Actions: approved apply | [Step 14](#step-14-merge-and-approve-the-deployment) |
| 7 | The containerized web app in the browser | [Step 15](#step-15-open-the-app-in-the-browser) |
| 8 | Azure Portal: resource group and resources | [Step 16](#step-16-check-the-resources-in-the-azure-portal) |

## Step-by-step solution

### Step 1: Prerequisites

| Tool | Used for | Check |
|---|---|---|
| Azure for Students subscription | Hosting the container | `az account show` |
| Azure CLI | Logging in, state storage, service principal | `az version` |
| Terraform >= 1.0 | Infrastructure as Code | `terraform -version` |
| Docker Desktop | Building and testing the image | `docker --version` |
| Git + GitHub account | Code and CI/CD | `git --version` |
| Docker Hub account | Public image registry | `docker login` |

### Step 2: Create the repository and clone it

1. Create the public repository `cloudscale-project2` on GitHub and add the team member as a collaborator.
2. Clone it:

   ```bash
   git clone https://github.com/sanad4427-eng/cloudscale-project2.git
   cd cloudscale-project2
   ```

3. Work on branches only (`feature/...`, `docs/...`) and merge through pull requests. Every push to `main` starts a deployment.

### Step 3: Write the web app

`index.html` is a single static page with inline CSS. It shows the CloudScale title and the message:

> Hello from **Sanad Hewadi** and **Alzubair Alojali**! This page is served by our own Docker image running on Azure.

### Step 4: Write the Dockerfile

```dockerfile
# CloudScale web app: a static page served by nginx
FROM nginx:alpine

# Replace the default nginx page with our app
COPY index.html /usr/share/nginx/html/index.html

# nginx listens on port 80
EXPOSE 80

CMD ["nginx", "-g", "daemon off;"]
```

`.dockerignore` sends only `index.html` to the build, so the image never contains Terraform files or secrets.

### Step 5: Build and test the image locally

```bash
docker build --platform linux/amd64 -t alzubairalojali/cloudscale-app:v1 .
docker images alzubairalojali/cloudscale-app
docker run -d --name cloudscale-test -p 8080:80 alzubairalojali/cloudscale-app:v1
# open http://localhost:8080, then remove the test container
docker rm -f cloudscale-test
```

`--platform linux/amd64` matters because Azure Container Instances runs Linux containers on amd64.

**Screenshot 1: Docker image build successful (terminal)**

![Docker build](screenshots/01-docker-build.png)

### Step 6: Push the image to Docker Hub

```bash
docker login
docker push alzubairalojali/cloudscale-app:v1
```

On Docker Hub, check that the repository `alzubairalojali/cloudscale-app` is **Public**, so ACI can pull it without registry credentials.

**Screenshot 2: Docker image pushed to Docker Hub**

![Docker Hub](screenshots/02-docker-hub.png)

### Step 7: Create the remote state storage

```bash
az login
az group create --name terraform-state-rg --location germanywestcentral
az storage account create --name tfstatesanad1148 --resource-group terraform-state-rg \
  --location germanywestcentral --sku Standard_LRS
az storage container create --name tfstate --account-name tfstatesanad1148
```

### Step 8: Write the Terraform code

**`providers.tf`**: provider and remote backend

```hcl
terraform {
  required_version = ">= 1.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 3.0"
    }
  }

  backend "azurerm" {
    resource_group_name  = "terraform-state-rg"
    storage_account_name = "tfstatesanad1148"
    container_name       = "tfstate"
    key                  = "cloudscale-project2.tfstate"
  }
}

provider "azurerm" {
  features {}
}
```

**`variables.tf`**: 4 variables

| Variable | Default | Meaning |
|---|---|---|
| `student_name` | `sanad-zubair` | Used in resource names and the `StudentName` tag |
| `location` | `germanywestcentral` | Azure region allowed for Azure for Students |
| `docker_image` | `alzubairalojali/cloudscale-app:v1` | Image the container runs (first deployment used `nginx:alpine`) |
| `dns_label` | `sanad-zubair-proj2` | DNS label for the public URL |

**`main.tf`**: Resource Group and Container Instance with the required tags

```hcl
locals {
  common_tags = {
    Project     = "Project2"
    Environment = "production"
    StudentName = var.student_name
  }
}

resource "azurerm_resource_group" "rg" {
  name     = "${var.student_name}-proj2-aci-rg"
  location = var.location
  tags     = local.common_tags
}

resource "azurerm_container_group" "aci" {
  name                = "${var.student_name}-proj2-aci"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  os_type             = "Linux"
  ip_address_type     = "Public"
  dns_name_label      = var.dns_label

  container {
    name   = "web"
    image  = var.docker_image
    cpu    = "0.5"
    memory = "1.0"

    ports {
      port     = 80
      protocol = "TCP"
    }
  }

  tags = local.common_tags
}
```

**`outputs.tf`**: 4 outputs: `resource_group_name`, `public_ip`, `fqdn`, `app_url`.

**`.gitignore`**: `.terraform/`, `*.tfstate`, `*.tfstate.*`, `crash.log`, `terraform.tfvars`, so state files and local variable files never reach GitHub.

### Step 9: First deployment from the terminal

The first deployment was run once from the terminal, with the public `nginx:alpine` image as a placeholder:

```bash
terraform init
terraform validate
terraform plan
terraform apply
```

`plan` shows **2 to add** (the resource group and the container group). `apply` creates them and prints the outputs.

**Screenshot 3: `terraform plan` output (terminal)**

![Terraform plan](screenshots/03-terraform-plan.png)

**Screenshot 4: `terraform apply` output (terminal)**

![Terraform apply](screenshots/04-terraform-apply.png)

### Step 10: Service principal and GitHub secrets

1. Create a service principal with the Contributor role on the subscription:

   ```bash
   az ad sp create-for-rbac --name "<SP_NAME>" --role Contributor \
     --scopes /subscriptions/<SUBSCRIPTION_ID>
   ```

2. In GitHub: **Settings > Secrets and variables > Actions > New repository secret**, add:

   | Secret | Value from the command output |
   |---|---|
   | `ARM_CLIENT_ID` | `appId` |
   | `ARM_CLIENT_SECRET` | `password` |
   | `ARM_TENANT_ID` | `tenant` |
   | `ARM_SUBSCRIPTION_ID` | the subscription ID |

### Step 11: Production environment with manual approval

1. In GitHub: **Settings > Environments > New environment**, name it `production`.
2. Tick **Required reviewers**, add the reviewer (Sanad) and save.

Any job that uses `environment: production` now waits for this reviewer.

### Step 12: Write the GitHub Actions workflow

`.github/workflows/terraform.yml`:

```yaml
name: Terraform CI/CD

on:
  pull_request:
    branches: [main]
  push:
    branches: [main]

permissions:
  contents: read

env:
  ARM_CLIENT_ID: ${{ secrets.ARM_CLIENT_ID }}
  ARM_CLIENT_SECRET: ${{ secrets.ARM_CLIENT_SECRET }}
  ARM_TENANT_ID: ${{ secrets.ARM_TENANT_ID }}
  ARM_SUBSCRIPTION_ID: ${{ secrets.ARM_SUBSCRIPTION_ID }}

jobs:
  terraform-plan:
    name: Terraform Plan
    if: github.event_name == 'pull_request'
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: hashicorp/setup-terraform@v3
      - run: terraform init
      - run: terraform validate
      - run: terraform plan

  terraform-apply:
    name: Terraform Apply
    if: github.event_name == 'push'
    runs-on: ubuntu-latest
    environment: production
    steps:
      - uses: actions/checkout@v4
      - uses: hashicorp/setup-terraform@v3
      - run: terraform init
      - run: terraform apply -auto-approve
```

It was added in pull request [#1](https://github.com/sanad4427-eng/cloudscale-project2/pull/1) and tested end to end there.

### Step 13: Deploy the app through a pull request

```bash
git checkout -b feature/app
# add index.html, Dockerfile, .dockerignore and commit them
# in variables.tf change the docker_image default:
#   nginx:alpine  ->  alzubairalojali/cloudscale-app:v1
git commit -am "feat: Deploy the CloudScale app image to ACI"
git push -u origin feature/app
```

Open a pull request to `main` ([#8](https://github.com/sanad4427-eng/cloudscale-project2/pull/8)). The **Terraform Plan** job runs and shows:

```text
~ image = "nginx:alpine" -> "alzubairalojali/cloudscale-app:v1" # forces replacement
Plan: 1 to add, 0 to change, 1 to destroy.
```

Only the container group is replaced, the resource group is not touched. **Terraform Apply** is skipped on pull requests.

**Screenshot 5: GitHub Actions workflow showing a successful plan on the PR**

![GitHub Actions plan on PR](screenshots/05-github-actions-plan-pr.png)

### Step 14: Merge and approve the deployment

1. Merge the pull request. The push to `main` starts the **Terraform Apply** job.
2. The job stops with **Waiting for review: production needs your approval**.
3. The reviewer opens the run, clicks **Review deployments**, ticks `production` and clicks **Approve and deploy**.
4. `terraform apply -auto-approve` replaces the container with the new image.

**Screenshot 6: GitHub Actions workflow showing the approved apply**

![GitHub Actions approved apply](screenshots/06-github-actions-apply-approved.png)

### Step 15: Open the app in the browser

Get the address from the Terraform outputs or the Azure CLI:

```bash
terraform output app_url
az container show -g sanad-zubair-proj2-aci-rg -n sanad-zubair-proj2-aci \
  --query "{ip: ipAddress.ip, fqdn: ipAddress.fqdn}" -o table
```

Open `http://<public-ip>` or http://sanad-zubair-proj2.germanywestcentral.azurecontainer.io.

> **Note:** Azure Container Instances does not keep a static public IP. When Azure restarts or moves the container group, it gets a new IP (the screenshot below was taken at `http://72.144.188.193`; the IP has changed since). The DNS name **http://sanad-zubair-proj2.germanywestcentral.azurecontainer.io** always points to the current IP, so use it to open the app.

**Screenshot 7: The containerized web app in the browser**

![App in browser](screenshots/07-app-in-browser.png)

### Step 16: Check the resources in the Azure Portal

In the Azure Portal open **Resource groups > sanad-zubair-proj2-aci-rg**. It contains the container instance `sanad-zubair-proj2-aci`, and both carry the tags `Project = Project2`, `Environment = production` and `StudentName = sanad-zubair`.

**Screenshot 8: Azure Portal showing the resource group and resources**

![Azure Portal](screenshots/08-azure-portal.png)

### Step 17: Clean up (after grading)

```bash
terraform destroy
```

This removes the resource group and the container instance. The state storage account is removed separately with `az group delete --name terraform-state-rg`.
