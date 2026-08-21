# Terraform state

State is local by default so that a first run needs nothing set up in advance. That is
fine for a solo throwaway demo and wrong for anything else.

## Why move it

Terraform writes every resource attribute to state **in plaintext**, including values
marked `sensitive`. For this stack that means the Datadog API key and the groundcover
ingestion key. `.gitignore` keeps state out of git, but the file is still sitting
unencrypted on whichever machine ran `terraform apply`.

Local state also means:

- Only one person can apply, and only from one machine.
- No locking, so two concurrent applies can corrupt state.
- If the file is lost, Terraform no longer knows the infrastructure exists. The cluster,
  VPC, and NAT gateway keep running and billing, and have to be found and deleted by hand.

## How to move it

Each cloud root has a `backend.tf` with a commented block and the exact commands to create
the bucket or storage account. Create the storage, uncomment the block, then:

```bash
terraform -chdir=terraform/aws init -migrate-state
```

Terraform copies the existing state up and asks for confirmation. Verify with
`terraform -chdir=terraform/aws state list` before deleting the local file.

## If you already applied locally

Do not delete `terraform.tfstate` to "start clean". It is the only record of what exists.
Either migrate it as above, or run `terraform destroy` first and then switch.

## Rotating keys that reached state

A key that has been written to local state should be treated as exposed if that machine
is shared or backed up. Rotate in Datadog (Organization Settings -> API Keys) and
groundcover (Settings -> Access -> Ingestion Keys), update `.env`, and re-run the deploy.
