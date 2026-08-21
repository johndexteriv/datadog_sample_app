# Remote state for the GCP root. See terraform/BACKEND.md for the rationale.
#
#   gcloud storage buckets create gs://my-tfstate-bucket --location=us-central1
#   gcloud storage buckets update gs://my-tfstate-bucket --versioning
#
# then uncomment, fill in the bucket, and migrate:
#
#   terraform -chdir=terraform/gcp init -migrate-state

# terraform {
#   backend "gcs" {
#     bucket = "my-tfstate-bucket"
#     prefix = "datadog-sample-app/gcp"
#   }
# }
