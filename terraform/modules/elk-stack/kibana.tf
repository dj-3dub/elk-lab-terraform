resource "docker_container" "kibana" {
  name    = "${var.project_name}-kibana"
  image   = docker_image.kibana.image_id
  restart = "unless-stopped"

  networks_advanced {
    name    = docker_network.elk.name
    aliases = ["kibana"]
  }

  # Kibana maps these environment variables to kibana.yml settings, so no
  # config file with secrets has to be written to disk.
  env = concat([
    "SERVER_NAME=${var.project_name}",
    "ELASTICSEARCH_HOSTS=[\"http://elasticsearch:9200\"]",
    "ELASTICSEARCH_USERNAME=kibana_system",
    "ELASTICSEARCH_PASSWORD=${var.kibana_system_password}",
    "XPACK_SECURITY_ENCRYPTIONKEY=${var.kibana_encryption_keys.security}",
    "XPACK_ENCRYPTEDSAVEDOBJECTS_ENCRYPTIONKEY=${var.kibana_encryption_keys.encrypted_saved_objects}",
    "XPACK_REPORTING_ENCRYPTIONKEY=${var.kibana_encryption_keys.reporting}",
    "TELEMETRY_OPTIN=false",
    ],
    local.kibana_public_url == null ? [] : ["SERVER_PUBLICBASEURL=${local.kibana_public_url}"],
  )

  ports {
    internal = 5601
    external = 5601
    ip       = var.kibana_bind_ip
  }

  # Kibana answers unauthenticated requests with a redirect to the login page
  # once it is ready, and with 503 while it is still starting.
  healthcheck {
    test         = ["CMD-SHELL", "curl -s -I http://127.0.0.1:5601 | grep -q 'HTTP/1.1 302 Found'"]
    interval     = "10s"
    timeout      = "10s"
    retries      = 30
    start_period = "60s"
  }

  # Data views are created through the Kibana API after this.
  wait         = true
  wait_timeout = 600

  log_driver = "json-file"
  log_opts   = local.log_opts

  depends_on = [elasticstack_elasticsearch_security_system_user.kibana_system]
}

# Data views so Discover works on first login.

resource "elasticstack_kibana_data_view" "logs" {
  data_view = {
    id              = "elk-lab-logs"
    name            = "Logs (nginx + containers)"
    title           = "logs-*-*"
    time_field_name = "@timestamp"
  }

  depends_on = [docker_container.kibana]
}

resource "elasticstack_kibana_data_view" "nginx" {
  data_view = {
    id              = "elk-lab-nginx-access"
    name            = "nginx access logs"
    title           = "logs-nginx.access-*"
    time_field_name = "@timestamp"
  }

  depends_on = [docker_container.kibana]
}

resource "elasticstack_kibana_data_view" "metrics" {
  data_view = {
    id              = "elk-lab-metricbeat"
    name            = "Metricbeat (host + Docker)"
    title           = "metricbeat-*"
    time_field_name = "@timestamp"
  }

  depends_on = [docker_container.kibana]
}
