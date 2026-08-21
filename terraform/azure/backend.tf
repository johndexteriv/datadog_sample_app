# Remote state for the Azure root. See terraform/BACKEND.md for the rationale.
#
#   az group create --name tfstate-rg --location eastus
#   az storage account create --name mytfstate --resource-group tfstate-rg \
#     --sku Standard_LRS --encryption-services blob
#   az storage container create --name tfstate --account-name mytfstate
#
# then uncomment, fill in the account, and migrate:
#
#   terraform -chdir=terraform/azure init -migrate-state

# terraform {
#   backend "azurerm" {
#     resource_group_name  = "tfstate-rg"
#     storage_account_name = "mytfstate"
#     container_name       = "tfstate"
#     key                  = "datadog-sample-app/azure/terraform.tfstate"
#   }
# }
