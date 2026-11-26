variable "project_name" {
  description = "Prefix for every Docker resource."
  type        = string
}

variable "domain" {
  description = "Hostname for Kibana's public base URL, or null to leave it unset."
  type        = string
}

variable "stack_version" {
  description = "Elastic Stack image version."
  type        = string
}

variable "es_java_opts" {
  description = "JVM options for Elasticsearch."
  type        = string
}

variable "logstash_java_opts" {
  description = "JVM options for Logstash."
  type        = string
}

variable "elasticsearch_bind_ip" {
  description = "Host IP for Elasticsearch's published port."
  type        = string
}

variable "kibana_bind_ip" {
  description = "Host IP for Kibana's published port."
  type        = string
}

variable "logstash_bind_ip" {
  description = "Host IP for the Logstash Beats input."
  type        = string
}

variable "demo_logs_dir" {
  description = "Absolute host path that Filebeat reads demo nginx logs from."
  type        = string
}

variable "elastic_password" {
  description = "Password for the elastic superuser."
  type        = string
  sensitive   = true
}

variable "kibana_system_password" {
  description = "Password for the kibana_system user."
  type        = string
  sensitive   = true
}

variable "ingest_writer_password" {
  description = "Password for the ingest_writer user."
  type        = string
  sensitive   = true
}

variable "kibana_encryption_keys" {
  description = "Kibana encryption keys."
  type = object({
    security                = string
    encrypted_saved_objects = string
    reporting               = string
  })
  sensitive = true
}
