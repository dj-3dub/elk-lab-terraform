# Secrets are generated on the first apply and kept in Terraform state, so a
# plain `terraform apply` works with no tfvars file. Supplying a value in
# terraform.tfvars overrides the generated one.
#
# Terraform state therefore contains these secrets: keep terraform.tfstate
# private (it is git-ignored).

resource "random_password" "elastic" {
  length           = 24
  special          = true
  override_special = "-_"
}

resource "random_password" "kibana_system" {
  length           = 24
  special          = true
  override_special = "-_"
}

resource "random_password" "ingest_writer" {
  length           = 24
  special          = true
  override_special = "-_"
}

resource "random_password" "kibana_key" {
  for_each = toset(["security", "encrypted_saved_objects", "reporting"])

  length  = 48
  special = false
}

locals {
  elastic_password       = coalesce(var.elastic_password, random_password.elastic.result)
  kibana_system_password = coalesce(var.kibana_system_password, random_password.kibana_system.result)
  ingest_writer_password = coalesce(var.ingest_writer_password, random_password.ingest_writer.result)

  kibana_encryption_keys = var.kibana_encryption_keys != null ? var.kibana_encryption_keys : {
    security                = random_password.kibana_key["security"].result
    encrypted_saved_objects = random_password.kibana_key["encrypted_saved_objects"].result
    reporting               = random_password.kibana_key["reporting"].result
  }
}
