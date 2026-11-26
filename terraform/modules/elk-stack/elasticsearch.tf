resource "docker_container" "elasticsearch" {
  name    = "${var.project_name}-es01"
  image   = docker_image.elasticsearch.image_id
  restart = "unless-stopped"

  networks_advanced {
    name    = docker_network.elk.name
    aliases = ["elasticsearch"]
  }

  env = [
    "node.name=es01",
    "cluster.name=${var.project_name}",
    "discovery.type=single-node",
    "bootstrap.memory_lock=true",
    "xpack.security.enabled=true",
    "xpack.license.self_generated.type=basic",
    "ingest.geoip.downloader.enabled=false",
    "ES_JAVA_OPTS=${var.es_java_opts}",
    "ELASTIC_PASSWORD=${var.elastic_password}",
  ]

  ulimit {
    name = "memlock"
    soft = -1
    hard = -1
  }

  ulimit {
    name = "nofile"
    soft = 65536
    hard = 65536
  }

  mounts {
    target = "/usr/share/elasticsearch/data"
    type   = "volume"
    source = docker_volume.es_data.name
  }

  ports {
    internal = 9200
    external = 9200
    ip       = var.elasticsearch_bind_ip
  }

  # Healthy only once the cluster answers authenticated requests at yellow or better.
  healthcheck {
    test = [
      "CMD-SHELL",
      "curl -fs -u \"elastic:$ELASTIC_PASSWORD\" 'http://127.0.0.1:9200/_cluster/health?wait_for_status=yellow&timeout=5s' >/dev/null || exit 1",
    ]
    interval     = "10s"
    timeout      = "10s"
    retries      = 30
    start_period = "30s"
  }

  # Users and roles are created right after this, so wait until it is healthy.
  wait         = true
  wait_timeout = 300

  log_driver = "json-file"
  log_opts   = local.log_opts
}
