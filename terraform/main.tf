# 1. Configure the Azure provider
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

data "azurerm_storage_account" "existing_sa" {
  name                = "blobstoragepractice21"     # Replace with your Storage Account name
  resource_group_name = "github-rg"     # Replace with your Resource Group name
}

# 2. Create the NEW Container inside that Storage Account
resource "azurerm_storage_container" "new_container" {
  name                  = "app-data"                                # Your new container name
  storage_account_id    = data.azurerm_storage_account.existing_sa.name
  container_access_type = "private"                                 # Options: private, blob, container
}
