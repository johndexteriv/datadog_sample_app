terraform {
  required_version = ">= 1.5"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 5.0"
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

provider "google" {
  project = var.project_id
  region  = var.gcp_region
}

resource "google_project_service" "container" {
  service            = "container.googleapis.com"
  disable_on_destroy = false
}

resource "google_project_service" "artifactregistry" {
  service            = "artifactregistry.googleapis.com"
  disable_on_destroy = false
}

resource "google_compute_network" "app" {
  name                    = "${var.cluster_name}-vpc"
  auto_create_subnetworks = false

  depends_on = [google_project_service.container]
}

resource "google_compute_subnetwork" "app" {
  name          = "${var.cluster_name}-subnet"
  ip_cidr_range = var.subnet_cidr
  region        = var.gcp_region
  network       = google_compute_network.app.id
}

resource "google_container_cluster" "app" {
  name     = var.cluster_name
  location = var.gcp_region

  network    = google_compute_network.app.id
  subnetwork = google_compute_subnetwork.app.id

  remove_default_node_pool = true
  initial_node_count       = 1
  deletion_protection      = false

  ip_allocation_policy {}

  release_channel {
    channel = var.release_channel
  }

  depends_on = [google_project_service.container]
}

resource "google_container_node_pool" "default" {
  name       = "default"
  location   = var.gcp_region
  cluster    = google_container_cluster.app.name
  node_count = var.node_count

  node_config {
    machine_type = var.node_machine_type
    disk_size_gb = var.node_disk_size_gb
    oauth_scopes = [
      "https://www.googleapis.com/auth/cloud-platform",
    ]

    labels = {
      environment = var.environment
    }
  }
}

resource "google_artifact_registry_repository" "app" {
  location      = var.gcp_region
  repository_id = var.repository_name
  description   = "Datadog sample app images"
  format        = "DOCKER"

  depends_on = [google_project_service.artifactregistry]
}

data "google_client_config" "default" {}

locals {
  registry_url = "${var.gcp_region}-docker.pkg.dev/${var.project_id}/${google_artifact_registry_repository.app.repository_id}/datadog-sample-app"
}

provider "kubernetes" {
  host                   = "https://${google_container_cluster.app.endpoint}"
  token                  = data.google_client_config.default.access_token
  cluster_ca_certificate = base64decode(google_container_cluster.app.master_auth[0].cluster_ca_certificate)
}

provider "helm" {
  kubernetes {
    host                   = "https://${google_container_cluster.app.endpoint}"
    token                  = data.google_client_config.default.access_token
    cluster_ca_certificate = base64decode(google_container_cluster.app.master_auth[0].cluster_ca_certificate)
  }
}

module "kubernetes_app" {
  source = "../modules/kubernetes-app"

  cluster_name              = google_container_cluster.app.name
  environment               = var.environment
  app_image                 = var.app_image
  app_replicas              = var.app_replicas
  datadog_api_key           = var.datadog_api_key
  datadog_site              = var.datadog_site
  groundcover_ingestion_key = var.groundcover_ingestion_key
  groundcover_site          = var.groundcover_site

  depends_on = [google_container_node_pool.default]
}
