locals {
  elastic_registry = "docker.elastic.co"

  # Rotate container logs so a long-running lab doesn't fill the disk.
  log_opts = {
    max-size = "10m"
    max-file = "3"
  }

  # Only set when a real hostname is configured. Without it, Kibana builds
  # links from the address the browser used.
  kibana_public_url = var.domain == null ? null : "http://${var.domain}:5601"
}

resource "docker_network" "elk" {
  name = "${var.project_name}-net"
}

resource "docker_volume" "es_data" {
  name = "${var.project_name}-es-data"
}

# ----- Images -----

resource "docker_image" "elasticsearch" {
  name         = "${local.elastic_registry}/elasticsearch/elasticsearch:${var.stack_version}"
  keep_locally = true
}

resource "docker_image" "kibana" {
  name         = "${local.elastic_registry}/kibana/kibana:${var.stack_version}"
  keep_locally = true
}

resource "docker_image" "logstash" {
  name         = "${local.elastic_registry}/logstash/logstash:${var.stack_version}"
  keep_locally = true
}

resource "docker_image" "filebeat" {
  name         = "${local.elastic_registry}/beats/filebeat:${var.stack_version}"
  keep_locally = true
}

resource "docker_image" "metricbeat" {
  name         = "${local.elastic_registry}/beats/metricbeat:${var.stack_version}"
  keep_locally = true
}
