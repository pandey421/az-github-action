# Deploy Azure Blob Storage Container via GitHub Actions & Terraform (OIDC)

This guide documents the end-to-end setup for provisioning an Azure Blob Storage container inside an existing Storage Account (`blobstoragepractice21`) using **Terraform** and **GitHub Actions** with passwordless **OpenID Connect (OIDC)** authentication.

---

## 1. Azure Portal Setup

### Step 1: Create an App Registration
1. Go to **Azure Portal** > **Microsoft Entra ID** > **App registrations** > **+ New registration**.
2. Name the app (e.g., `github-blob-deploy`) and click **Register**.
3. From the **Overview** page, copy:
   - **Application (client) ID**
   - **Directory (tenant) ID**
4. Also copy your **Subscription ID** from your Azure Subscription or Storage Account overview page.

### Step 2: Configure Federated Identity Credentials (OIDC)
1. Open your App Registration > **Certificates & secrets** > **Federated credentials** tab > **+ Add credential**.
2. Select **Federated credential scenario**: `GitHub Actions deploying Azure resources`.
3. Enter the exact repository details (case-sensitive):
   - **Organization:** `pandey421`
   - **Repository:** `az-github-action`
   - **Entity type:** `Branch`
   - **GitHub branch name:** `main`
4. Confirm the generated values match:
   - **Issuer:** `https://githubusercontent.com`
   - **Subject identifier:** `repo:pandey421/az-github-action:ref:refs/heads/main`
   - **Audience:** `api://AzureADTokenExchange`
5. Click **Add**.

### Step 3: Assign Azure RBAC Roles to the Storage Account
1. Navigate to your existing Storage Account: **`blobstoragepractice21`** (in Resource Group **`github-rg`**).
2. Go to **Access Control (IAM)** > **+ Add** > **Add role assignment**.
3. Assign **Storage Account Contributor** (required for Terraform to read the storage account and create containers):
   - Select **User, group, or service principal** > search for your App Registration (`github-blob-deploy`) > **Review + assign**.
4. *(Optional)* Assign **Storage Blob Data Contributor** if you also plan to upload/read/delete blob files inside containers.
5. Wait 1–2 minutes for RBAC permissions to propagate.

---

## 2. GitHub Repository Setup

### Add GitHub Actions Secrets
Go to your GitHub repository (`pandey421/az-github-action`) > **Settings** > **Secrets and variables** > **Actions** > **New repository secret**, and add:

| Secret Name | Value Source |
| :--- | :--- |
| `AZURE_CLIENT_ID` | App Registration **Application (client) ID** |
| `AZURE_TENANT_ID` | App Registration **Directory (tenant) ID** |
| `AZURE_SUBSCRIPTION_ID` | Your Azure **Subscription ID** |

---

## 3. Repository Code

### `main.tf`
References the existing Storage Account created in the Portal and creates a new private container (`app-data`):

```hcl
terraform {
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 3.0"
    }
  }
}

provider "azurerm" {
  features {}
  use_oidc = true
}

# Reference existing Storage Account created in the Azure Portal
data "azurerm_storage_account" "existing_sa" {
  name                = "blobstoragepractice21"
  resource_group_name = "github-rg"
}

# Create a new Blob Container inside the existing Storage Account
resource "azurerm_storage_container" "new_container" {
  name                  = "app-data"
  storage_account_name  = data.azurerm_storage_account.existing_sa.name
  container_access_type = "private"
}
```

### `.github/workflows/terraform-deploy.yml`
Authenticates via OIDC environment variables (`ARM_*`) and runs Terraform:

```yaml
name: Create Blob Container with Terraform

on:
  push:
    branches: [ main ]

permissions:
  id-token: write
  contents: read

jobs:
  terraform:
    runs-on: ubuntu-latest
    env:
      ARM_CLIENT_ID: \${{ secrets.AZURE_CLIENT_ID }}
      ARM_TENANT_ID: \${{ secrets.AZURE_TENANT_ID }}
      ARM_SUBSCRIPTION_ID: \${{ secrets.AZURE_SUBSCRIPTION_ID }}
      ARM_USE_OIDC: true

    steps:
      - name: Checkout repository
        uses: actions/checkout@v4

      - name: Setup Terraform
        uses: hashicorp/setup-terraform@v3

      - name: Terraform Init
        run: terraform init

      - name: Terraform Plan
        run: terraform plan -out=tfplan

      - name: Terraform Apply
        run: terraform apply -auto-approve tfplan
```

---

## 4. Troubleshooting & Issues Resolved

### Issue 1: `AADSTS700213: No matching federated identity record found`
- **Error:** `No matching federated identity record found for presented assertion subject 'repo:pandey421/az-github-action:ref:refs/heads/main'`
- **Cause:** The Federated Credential in Entra ID did not case-sensitively match the exact organization (`pandey421`), repository (`az-github-action`), or branch (`main`) claims sent by GitHub Actions.
- **Fix:** Updated the Federated Credential **Entity type** to `Branch` (`main`) so the Subject identifier matched `repo:pandey421/az-github-action:ref:refs/heads/main` character-for-character.

### Issue 2: `Unsupported argument "storage_account_id"` / `Missing required argument "storage_account_name"`
- **Error:** Terraform failed on `azurerm_storage_container` because `storage_account_id` was used while running `azurerm` provider `v3.x`.
- **Cause:** `storage_account_id` was introduced in `azurerm` `v4.x`, whereas `v3.x` requires `storage_account_name`.
- **Fix:** Replaced `storage_account_id = data.azurerm_storage_account.existing_sa.id` with `storage_account_name = data.azurerm_storage_account.existing_sa.name`.

### Issue 3: `403 Forbidden (AuthorizationFailed)` on `Microsoft.Storage/storageAccounts/read`
- **Error:** `The client ... does not have authorization to perform action 'Microsoft.Storage/storageAccounts/read' over scope '.../storageAccounts/blobstoragepractice21'`
- **Cause:** The App Registration only had **Storage Blob Data Contributor** (data-plane access for files/blobs), which does not grant control-plane permissions for Terraform to read Storage Account metadata or create containers.
- **Fix:** Assigned the **Storage Account Contributor** role to the App Registration on the `blobstoragepractice21` Storage Account under **Access Control (IAM)**.
