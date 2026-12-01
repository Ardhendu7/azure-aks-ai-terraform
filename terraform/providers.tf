terraform {
  required_version = ">= 1.5.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
  }

  # Configure an Azure Blob backend before using GitHub-hosted plan/apply.
  # See README.md. Never commit state files.
  
  backend "azurerm" {
    resource_group_name   = "rg-tfstate-lab"
    storage_account_name  = "stotfstatelab12345"
    container_name        = "tfstate"
    key                   = "aks-ai-lab.tfstate"
    use_azuread_auth      = true
  }
  
}

provider "azurerm" {
  features {}
  resource_provider_registrations = "none"
}
