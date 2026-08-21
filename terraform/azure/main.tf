terraform {
  required_version = ">= 1.5"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 3.100"
    }
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = "~> 2.23"
    }
    helm = {
      source  = "hashicorp/helm"
      version = "~> 2.11"
    }
  }
}

provider "azurerm" {
  features {}
}

resource "azurerm_resource_group" "app" {
  name     = var.resource_group_name
  location = var.azure_location

  tags = {
    Environment = var.environment
  }
}

resource "azurerm_virtual_network" "app" {
  name                = "${var.cluster_name}-vnet"
  address_space       = [var.vnet_cidr]
  location            = azurerm_resource_group.app.location
  resource_group_name = azurerm_resource_group.app.name

  tags = {
    Environment = var.environment
  }
}

resource "azurerm_subnet" "aks" {
  name                 = "${var.cluster_name}-subnet"
  resource_group_name  = azurerm_resource_group.app.name
  virtual_network_name = azurerm_virtual_network.app.name
  address_prefixes     = [var.aks_subnet_cidr]
}

resource "azurerm_container_registry" "app" {
  count = var.create_registry ? 1 : 0

  name                = var.acr_name
  resource_group_name = azurerm_resource_group.app.name
  location            = azurerm_resource_group.app.location
  sku                 = var.acr_sku
  admin_enabled       = false

  tags = {
    Environment = var.environment
  }
}

resource "azurerm_kubernetes_cluster" "app" {
  name                = var.cluster_name
  location            = azurerm_resource_group.app.location
  resource_group_name = azurerm_resource_group.app.name
  dns_prefix          = var.cluster_name
  kubernetes_version  = var.kubernetes_version

  default_node_pool {
    name           = "default"
    node_count     = var.node_count
    vm_size        = var.node_vm_size
    vnet_subnet_id = azurerm_subnet.aks.id
  }

  identity {
    type = "SystemAssigned"
  }

  network_profile {
    network_plugin = "azure"
  }

  tags = {
    Environment = var.environment
  }
}

resource "azurerm_role_assignment" "acr_pull" {
  count = var.create_registry ? 1 : 0

  scope                = azurerm_container_registry.app[0].id
  role_definition_name = "AcrPull"
  principal_id         = azurerm_kubernetes_cluster.app.kubelet_identity[0].object_id
}

locals {
  # Null unless a private registry was requested. The app image is public, so nothing
  # needs to be built or pushed for a normal deploy.
  registry_url = var.create_registry ? "${one(azurerm_container_registry.app[*].login_server)}/datadog-sample-app" : null
}

provider "kubernetes" {
  host                   = azurerm_kubernetes_cluster.app.kube_config[0].host
  client_certificate     = base64decode(azurerm_kubernetes_cluster.app.kube_config[0].client_certificate)
  client_key             = base64decode(azurerm_kubernetes_cluster.app.kube_config[0].client_key)
  cluster_ca_certificate = base64decode(azurerm_kubernetes_cluster.app.kube_config[0].cluster_ca_certificate)
}

provider "helm" {
  kubernetes {
    host                   = azurerm_kubernetes_cluster.app.kube_config[0].host
    client_certificate     = base64decode(azurerm_kubernetes_cluster.app.kube_config[0].client_certificate)
    client_key             = base64decode(azurerm_kubernetes_cluster.app.kube_config[0].client_key)
    cluster_ca_certificate = base64decode(azurerm_kubernetes_cluster.app.kube_config[0].cluster_ca_certificate)
  }
}

module "kubernetes_app" {
  source = "../modules/kubernetes-app"

  cluster_name = azurerm_kubernetes_cluster.app.name
  environment  = var.environment

  app_image_repository = var.app_image_repository
  app_image_tag        = var.app_image_tag
  app_replicas         = var.app_replicas
  app_chart            = var.app_chart
  app_chart_is_oci     = var.app_chart_is_oci
  app_chart_version    = var.app_chart_version

  datadog_api_key       = var.datadog_api_key
  datadog_site          = var.datadog_site
  datadog_chart_version = var.datadog_chart_version

  groundcover_ingestion_key = var.groundcover_ingestion_key
  groundcover_site          = var.groundcover_site
  groundcover_chart_version = var.groundcover_chart_version

  depends_on = [azurerm_kubernetes_cluster.app, azurerm_role_assignment.acr_pull]
}
