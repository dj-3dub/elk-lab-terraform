output "container_names" {
  description = "Names of the containers in the stack."
  value = [
    docker_container.elasticsearch.name,
    docker_container.kibana.name,
    docker_container.logstash.name,
    docker_container.filebeat.name,
    docker_container.metricbeat.name,
  ]
}

output "kibana_public_url" {
  description = "Kibana's public base URL, or null when no domain is set."
  value       = local.kibana_public_url
}
