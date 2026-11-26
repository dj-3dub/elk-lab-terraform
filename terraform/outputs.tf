output "kibana_url" {
  description = "Kibana URL: the configured domain, or localhost when none is set."
  value       = "http://${coalesce(var.domain, "localhost")}:5601"
}

output "project_name" {
  description = "Prefix of every container, network, and volume. Used by the Makefile and deploy.sh."
  value       = var.project_name
}

output "elasticsearch_url" {
  description = "Elasticsearch HTTP endpoint on the Docker host."
  value       = "http://${var.elasticsearch_bind_ip == "0.0.0.0" ? "localhost" : var.elasticsearch_bind_ip}:9200"
}

output "elastic_username" {
  description = "Superuser to sign in to Kibana with."
  value       = "elastic"
}

output "elastic_password" {
  description = "Password for the elastic superuser. Read it with: terraform output -raw elastic_password"
  value       = local.elastic_password
  sensitive   = true
}

output "containers" {
  description = "Names of the containers Terraform manages."
  value       = module.elk.container_names
}
