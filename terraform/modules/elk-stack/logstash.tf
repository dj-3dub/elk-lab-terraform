resource "docker_container" "logstash" {
  name    = "${var.project_name}-logstash"
  image   = docker_image.logstash.image_id
  restart = "unless-stopped"

  networks_advanced {
    name    = docker_network.elk.name
    aliases = ["logstash"]
  }

  # The pipeline reads ES_USERNAME and ES_PASSWORD from the environment, so the
  # uploaded pipeline file contains no secrets.
  env = [
    "LS_JAVA_OPTS=${var.logstash_java_opts}",
    "XPACK_MONITORING_ENABLED=false",
    "ES_USERNAME=${elasticstack_elasticsearch_security_user.ingest_writer.username}",
    "ES_PASSWORD=${var.ingest_writer_password}",
  ]

  # Replaces the image's default pipeline. Changing the file replaces the container.
  upload {
    file    = "/usr/share/logstash/pipeline/logstash.conf"
    content = file("${path.module}/config/logstash/pipeline.conf")
  }

  ports {
    internal = 5044
    external = 5044
    ip       = var.logstash_bind_ip
  }

  healthcheck {
    test         = ["CMD-SHELL", "curl -fs http://127.0.0.1:9600/_node/pipelines/main >/dev/null || exit 1"]
    interval     = "10s"
    timeout      = "10s"
    retries      = 30
    start_period = "60s"
  }

  # Filebeat starts after this, so wait until the Beats input is listening.
  wait         = true
  wait_timeout = 300

  log_driver = "json-file"
  log_opts   = local.log_opts
}
