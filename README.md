# Azure AKS AI Lab — Terraform + GitHub Actions

A deliberately small learning lab: one AKS Linux system node, Ollama, and TinyLlama.
The AI endpoint is **private to the cluster** and accessed with `kubectl port-forward`.

> **Cost warning:** Azure's AKS Free tier removes the AKS management fee, not VM,
> managed disk, bandwidth, public IP, or other Azure charges. A running node costs
> money continuously. This repository does not guarantee a zero-cost deployment.
> Set an Azure budget alert first, verify your Free Account credits/expiry and
> regional quota, and destroy the stack when not using it.

## Architecture

GitHub Actions (OIDC) → Azure Resource Group → AKS (one Linux node) → Ollama
Deployment + ClusterIP Service + PVC → TinyLlama 1.1B. No ACR, load balancer,
public ingress, NAT Gateway, or Log Analytics workspace is provisioned.

The model is downloaded on first start from Ollama's model registry. The PVC
retains the model across pod restarts while the cluster exists. Destroying AKS
also deletes its dynamically provisioned disk.

## Prerequisites

- Azure subscription ID and tenant ID; an identity allowed to create an app
  registration/service principal and federated credential (or an existing app).
- Azure region quota for the selected VM SKU and permission to create AKS.
- GitHub repository and GitHub Actions enabled.
- Local tools: Azure CLI, Terraform >= 1.5, kubectl, Git.
- Choose a unique GitHub repository name. Keep the repository private if desired.

## Important sizing choice

Default node size is `Standard_B2s` (2 vCPU, 4 GiB). It is a low-cost starting
point, but Kubernetes + Ollama + TinyLlama may be memory constrained. If pods
are OOMKilled or remain Pending, use a larger compatible SKU (for example
`Standard_B2ms`, 2 vCPU / 8 GiB) only after checking its price and quota.
Availability and eligibility vary by subscription and region. The Terraform
configuration uses a single node; AKS system workloads share its resources.

## 1. Prepare Azure and budget guardrails

1. Sign in: `az login`
2. Select your subscription:
   `az account set --subscription <SUBSCRIPTION_ID>`
3. Verify:
   `az account show --output table`
4. In Azure Portal → Cost Management + Billing, check remaining credits and
   expiration. Create a budget alert (for example €5 or €10); alerts are not
   spending caps and may arrive after charges accrue.
5. Check VM SKU availability and quota in West Europe before applying.

## 2. Create the GitHub repository

Create an empty repository, e.g. `azure-aks-ai-terraform`, then push this folder.

```bash
git init
git add .
git commit -m "Initial Azure AKS AI lab"
git branch -M main
git remote add origin https://github.com/<OWNER>/azure-aks-ai-terraform.git
git push -u origin main
```

## 3. Bootstrap GitHub OIDC identity

Run this once from a trusted local machine with Azure CLI. It creates a service
principal app and grants it Contributor at **subscription scope** for the
simplest initial lab. This is broad permission. For production, replace it with
a least-privilege custom role and narrower scope. Do not put a client secret in
GitHub.

```bash
az login
az account set --subscription <SUBSCRIPTION_ID>
az ad app create --display-name "gh-aks-ai-lab"
```

Copy the returned `appId`, then:

```bash
APP_ID="<APP_ID>"
SUBSCRIPTION_ID="$(az account show --query id -o tsv)"
TENANT_ID="$(az account show --query tenantId -o tsv)"

az ad sp create --id "$APP_ID"
az role assignment create \
  --assignee "$APP_ID" \
  --role "Contributor" \
  --scope "/subscriptions/$SUBSCRIPTION_ID"
```

For a repository whose owner is `OWNER` and name is `REPO`, create a federated
credential for the `main` branch:

```bash
cat > federated-credential.json <<EOF
{
  "name": "github-main",
  "issuer": "https://token.actions.githubusercontent.com",
  "subject": "repo:OWNER/REPO:ref:refs/heads/main",
  "description": "GitHub Actions main branch",
  "audiences": ["api://AzureADTokenExchange"]
}
EOF

az ad app federated-credential create \
  --id "$APP_ID" \
  --parameters federated-credential.json

# Add the production-environment subject for terraform-apply.yml
python3 - <<'PY'
import json
p = "github-main-credential.json"
d = json.load(open(p))
d["name"] = "github-production"
d["subject"] = "repo:Ardhendu7@54166812/azure-aks-ai-terraform@1479042156:environment:production"
json.dump(d, open(p, "w"))
PY
az ad app federated-credential create \
  --id "$APP_ID" \
  --parameters github-main-credential.json
```

Create **two** federated credentials because the workflows use different subjects:
- Terraform apply uses the protected GitHub Environment `production`:
  `repo:OWNER/REPO:environment:production`
- App deployment runs from `main`:
  `repo:OWNER/REPO:ref:refs/heads/main`

Create both credentials (use unique names such as `github-production` and
`github-main`) with issuer `https://token.actions.githubusercontent.com` and
audience `api://AzureADTokenExchange`. In GitHub, create Settings → Environments
→ `production`, and enable required reviewers if available.

Add these GitHub **Actions repository variables** (Settings → Secrets and
variables → Actions → Variables):
- `AZURE_CLIENT_ID` = app ID
- `AZURE_TENANT_ID` = tenant ID
- `AZURE_SUBSCRIPTION_ID` = subscription ID

No Azure client secret is required. Restrict Actions permissions to the minimum
required. Review the broad Contributor grant before using this beyond a lab.

## 4. Terraform state

For the first run, this project uses local Terraform state on the runner only if
you execute locally. **Do not use the GitHub apply workflow with local state**:
GitHub-hosted runners are ephemeral and plan/apply would not share state.

Recommended: create a separate state storage account and container, then
uncomment/configure the `azurerm` backend in `terraform/providers.tf`. The
storage account name must be globally unique, lowercase, 3–24 characters.
Enable blob versioning and restrict access. Bootstrap it separately; do not
manage the backend storage account from the same state it stores.

Example backend block (replace values):

```hcl
terraform {
  backend "azurerm" {
    resource_group_name  = "YOUR_STATE_RG"
    storage_account_name = "YOUR_UNIQUE_STATE_ACCOUNT"
    container_name       = "tfstate"
    key                  = "aks-ai-lab.tfstate"
    use_azuread_auth     = true
  }
}
```

The GitHub workflow supports the backend once configured. Give the OIDC identity
the `Storage Blob Data Contributor` role on the state container/storage account.
For a first local-only experiment, run Terraform locally with local state and
do not run the GitHub apply workflow until remote state is configured.

After AKS exists, grant the GitHub service principal permission to retrieve
administrator kubeconfig for the app-deploy workflow. Run as an Azure owner or
user-access administrator, replacing values:

```bash
AKS_ID="$(az aks show -g aks-ai-lab-rg -n aks-ai-lab-aks --query id -o tsv)"
az role assignment create \
  --assignee "$APP_ID" \
  --role "Azure Kubernetes Service Cluster Admin Role" \
  --scope "$AKS_ID"
```

The app workflow then uses the cluster's local admin credential. Keep this
permission restricted to this lab cluster and remove it when finished.

## 5. Deploy locally first (recommended)

```bash
cd terraform
terraform init
terraform fmt -recursive
terraform validate
terraform plan -out=tfplan
terraform apply tfplan

az aks get-credentials \
  --resource-group "$(terraform output -raw resource_group_name)" \
  --name "$(terraform output -raw aks_cluster_name)" \
  --overwrite-existing

kubectl get nodes
kubectl apply -f ../kubernetes/namespace.yaml
kubectl apply -f ../kubernetes/ollama.yaml
kubectl -n ai-lab rollout status deployment/ollama --timeout=15m
```

Wait for the first model download to finish. Check:

```bash
kubectl -n ai-lab get pods,pvc,svc
kubectl -n ai-lab logs deployment/ollama
```

Access it locally:

```bash
kubectl -n ai-lab port-forward svc/ollama 11434:11434
```

In another terminal:

```bash
curl http://127.0.0.1:11434/api/generate \
  -H 'Content-Type: application/json' \
  -d '{"model":"tinyllama","prompt":"Explain Kubernetes simply.","stream":false}'
```

## 6. GitHub Actions

- `terraform-plan.yml`: fmt, validate, and plan on pull requests. Requires
  remote backend if you want durable shared state.
- `terraform-apply.yml`: manually triggered, protected `production` environment,
  OIDC login, plan and apply. Requires remote state first.
- `app-deploy.yml`: build/publish app image to GHCR and deploy Kubernetes
  manifests. The sample app is a small FastAPI proxy to Ollama. Make the GHCR
  package public for unauthenticated AKS pulls, or add an imagePullSecret.

For the first iteration, use local deployment commands above. Then configure
remote state, GitHub variables, OIDC federation and environment protection before
enabling the workflows. The workflow deploys app image to GHCR; make the GHCR
package public or configure AKS imagePullSecrets for a private package.

## 7. Destroy to stop most ongoing compute charges

```bash
cd terraform
terraform destroy
```

This removes AKS and its node resources. Check the resource group afterward for
leftovers. The state storage account (if created separately) is intentionally
not managed by this project and can continue to incur charges. GHCR may have
package storage limits/retention policies.

## Troubleshooting

- `SubscriptionNotRegistered`: register required providers:
  `az provider register --namespace Microsoft.ContainerService`
  `az provider register --namespace Microsoft.Compute`
  `az provider register --namespace Microsoft.Network`
- `QuotaExceeded` / SKU unavailable: check West Europe quota and try another
  region or supported SKU; do not assume Free Account includes every SKU.
- `Insufficient memory` / `OOMKilled`: use a larger node after checking cost.
- PVC pending: inspect `kubectl -n ai-lab describe pvc ollama-models`.
- Image pull denied: ensure the GHCR package is public or configure credentials.
- OIDC login failure: check exact issuer, audience, and subject (branch vs
  GitHub Environment subject).
- Terraform apply in GitHub without remote state: stop and configure remote
  state first; do not create competing independent states.

## Security notes

This is a learning lab, not a production reference architecture. The Ollama
service is ClusterIP only, with no authentication; port-forward is local
administrative access. Do not expose it publicly without authentication,
TLS, rate limits, network controls, and a security review. Pin container images
to digests for production and review model licensing/usage terms.
