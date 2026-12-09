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