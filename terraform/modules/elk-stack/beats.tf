# Both Beats run as root so they can read Docker's log files, the Docker
# socket, and host metrics. Every host path is mounted read-only.

resource "docker_container" "filebeat" {
  name    = "${var.project_name}-filebeat"
  image   = docker_image.filebeat.image_id
  user    = "0:0"
  restart = "unless-stopped"

  # The config file is owned by root inside the container, so the strict
  # permission check is not needed.
  command = ["filebeat", "-e", "--strict.perms=false"]

  networks_advanced {
    name = docker_network.elk.name
  }

  upload {
    file    = "/usr/share/filebeat/filebeat.yml"
    content = file("${path.module}/config/beats/filebeat.yml")
  }

  mounts {
    target    = "/var/lib/docker/containers"
    type      = "bind"
    source    = "/var/lib/docker/containers"
    read_only = true
  }

  mounts {
    target    = "/var/run/docker.sock"
    type      = "bind"
    source    = "/var/run/docker.sock"
    read_only = true
  }

  mounts {
    target    = "/host/var/log"
    type      = "bind"
    source    = "/var/log"
    read_only = true
  }

  mounts {
    target    = "/demo-logs"
    type      = "bind"
    source    = var.demo_logs_dir
    read_only = true
  }

  healthcheck {
    test         = ["CMD-SHELL", "curl -fs http://localhost:5066/ >/dev/null || exit 1"]
    interval     = "30s"
    timeout      = "10s"
    retries      = 5
    start_period = "30s"
  }

  log_driver = "json-file"
  log_opts   = local.log_opts

  depends_on = [docker_container.logstash]
}

resource "docker_container" "metricbeat" {
  name    = "${var.project_name}-metricbeat"
  image   = docker_image.metricbeat.image_id
  user    = "0:0"
  restart = "unless-stopped"

  command = ["metricbeat", "-e", "--strict.perms=false"]

  # Docker's default AppArmor profile stops the container reading
  # /proc/<pid>/io for host processes, so Metricbeat logs a non-fatal
  # "error fetching PID metrics ... permission denied" each period. CPU and
  # memory per process are still collected. Adding
  # security_opts = ["apparmor=unconfined"] removes the message, at the cost of
  # weaker isolation.

  networks_advanced {
    name = docker_network.elk.name
  }

  env = [
    "ES_USERNAME=${elasticstack_elasticsearch_security_user.ingest_writer.username}",
    "ES_PASSWORD=${var.ingest_writer_password}",
  ]

  upload {
    file    = "/usr/share/metricbeat/metricbeat.yml"
    content = file("${path.module}/config/beats/metricbeat.yml")
  }

  mounts {
    target    = "/var/run/docker.sock"
    type      = "bind"
    source    = "/var/run/docker.sock"
    read_only = true
  }

  mounts {
    target    = "/hostfs/sys/fs/cgroup"
    type      = "bind"
    source    = "/sys/fs/cgroup"
    read_only = true
  }

  mounts {
    target    = "/hostfs/proc"
    type      = "bind"
    source    = "/proc"
    read_only = true
  }

  mounts {
    target    = "/hostfs"
    type      = "bind"
    source    = "/"
    read_only = true
  }

  healthcheck {
    test         = ["CMD-SHELL", "curl -fs http://localhost:5066/ >/dev/null || exit 1"]
    interval     = "30s"
    timeout      = "10s"
    retries      = 5
    start_period = "30s"
  }

  log_driver = "json-file"
  log_opts   = local.log_opts
}
