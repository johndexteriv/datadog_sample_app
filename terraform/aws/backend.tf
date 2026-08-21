# Remote state for the AWS root.
#
# State is left local by default so a first-time `make up CLOUD=aws` needs no
# pre-existing bucket. Switch to remote state before anyone else runs this: local state
# is a single file on one laptop, and Terraform state stores every attribute in
# plaintext, including the Datadog API key and the groundcover ingestion key.
#
# To enable, create the bucket and table once:
#
#   aws s3api create-bucket --bucket my-tfstate-bucket --region us-east-1
#   aws s3api put-bucket-versioning --bucket my-tfstate-bucket \
#     --versioning-configuration Status=Enabled
#   aws s3api put-bucket-encryption --bucket my-tfstate-bucket \
#     --server-side-encryption-configuration \
#     '{"Rules":[{"ApplyServerSideEncryptionByDefault":{"SSEAlgorithm":"AES256"}}]}'
#   aws dynamodb create-table --table-name my-tfstate-locks \
#     --attribute-definitions AttributeName=LockID,AttributeType=S \
#     --key-schema AttributeName=LockID,KeyType=HASH --billing-mode PAY_PER_REQUEST
#
# then uncomment the block below, fill in the bucket, and migrate:
#
#   terraform -chdir=terraform/aws init -migrate-state
#
# See terraform/BACKEND.md for the GCP and Azure equivalents.

# terraform {
#   backend "s3" {
#     bucket         = "my-tfstate-bucket"
#     key            = "datadog-sample-app/aws/terraform.tfstate"
#     region         = "us-east-1"
#     encrypt        = true
#     dynamodb_table = "my-tfstate-locks"
#   }
# }
