# Users and roles managed through the Elasticsearch security API.
# Kibana authenticates as kibana_system. Logstash and Metricbeat share a
# least-privilege writer account instead of using the elastic superuser.

resource "elasticstack_elasticsearch_security_system_user" "kibana_system" {
  username = "kibana_system"
  password = var.kibana_system_password

  depends_on = [docker_container.elasticsearch]
}

resource "elasticstack_elasticsearch_security_role" "ingest_writer" {
  name        = "ingest_writer"
  description = "Write-only access for Logstash and Metricbeat."

  cluster = [
    "monitor",
    "manage_index_templates",
    "manage_ilm",
    "read_ilm",
    "read_pipeline",
  ]

  # Logstash writes to logs-<dataset>-lab data streams.
  indices {
    names      = ["logs-*-*"]
    privileges = ["create_doc", "auto_configure", "view_index_metadata"]
  }

  # Metricbeat creates and writes to its own metricbeat-<version> data stream.
  indices {
    names      = ["metricbeat-*"]
    privileges = ["create_doc", "auto_configure", "view_index_metadata", "manage"]
  }

  depends_on = [docker_container.elasticsearch]
}

resource "elasticstack_elasticsearch_security_user" "ingest_writer" {
  username  = "ingest_writer"
  roles     = [elasticstack_elasticsearch_security_role.ingest_writer.name]
  full_name = "Logstash and Metricbeat ingest account"

  # Write-only: the password is sent to Elasticsearch but not stored in this
  # resource's state. Changing the password changes the version and updates the user.
  password_wo         = var.ingest_writer_password
  password_wo_version = sha256(var.ingest_writer_password)
}
