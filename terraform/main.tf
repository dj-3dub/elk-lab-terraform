module "elk" {
  source = "./modules/elk-stack"

  project_name  = var.project_name
  domain        = var.domain
  stack_version = var.stack_version

  es_java_opts       = var.es_java_opts
  logstash_java_opts = var.logstash_java_opts

  elasticsearch_bind_ip = var.elasticsearch_bind_ip
  kibana_bind_ip        = var.kibana_bind_ip
  logstash_bind_ip      = var.logstash_bind_ip

  demo_logs_dir = coalesce(var.demo_logs_dir, abspath("${path.root}/../demo-logs"))

  elastic_password       = local.elastic_password
  kibana_system_password = local.kibana_system_password
  ingest_writer_password = local.ingest_writer_password
  kibana_encryption_keys = local.kibana_encryption_keys
}
