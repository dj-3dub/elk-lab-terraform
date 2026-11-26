locals {
  # Characters allowed in user-supplied passwords. Passwords end up in container
  # environment variables and health-check shell commands, so quotes, spaces,
  # backslashes and `$` are excluded to keep them shell-safe.
  password_regex = "^[A-Za-z0-9._~!@#%^*+=-]{12,128}$"
}

# ----- General -----

variable "project_name" {
  description = "Prefix for every Docker resource (containers, network, volumes)."
  type        = string
  default     = "elk-lab"

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{1,30}$", var.project_name))
    error_message = "project_name must be 2-31 lowercase letters, digits, or hyphens."
  }
}

variable "domain" {
  description = "Hostname that users reach Kibana on, if it has one (for example a DNS name for the lab VM). Kibana uses it to build share and report links. Leave null to use whatever address the browser connects to."
  type        = string
  default     = null

  validation {
    condition     = var.domain == null || can(regex("^[A-Za-z0-9]([A-Za-z0-9.-]*[A-Za-z0-9])?$", var.domain))
    error_message = "domain must be a plain hostname such as elk.example.internal, without a scheme or port."
  }
}

variable "docker_host" {
  description = "Docker daemon address used by the Docker provider."
  type        = string
  default     = "unix:///var/run/docker.sock"
}

# ----- Versions -----

variable "stack_version" {
  description = "Elastic Stack version for Elasticsearch, Kibana, Logstash, Filebeat, and Metricbeat."
  type        = string
  default     = "9.5.7"

  validation {
    condition     = can(regex("^[0-9]+\\.[0-9]+\\.[0-9]+$", var.stack_version))
    error_message = "stack_version must be an exact version such as 9.5.7."
  }
}

# ----- Sizing -----

variable "es_java_opts" {
  description = "JVM options for Elasticsearch. Keep -Xms and -Xmx equal."
  type        = string
  default     = "-Xms2g -Xmx2g"
}

variable "logstash_java_opts" {
  description = "JVM options for Logstash."
  type        = string
  default     = "-Xms1g -Xmx1g"
}

# ----- Networking -----

variable "elasticsearch_bind_ip" {
  description = "Host IP that Elasticsearch's port 9200 is published on. Use 0.0.0.0 to expose it to the network."
  type        = string
  default     = "127.0.0.1"
}

variable "kibana_bind_ip" {
  description = "Host IP that Kibana (5601) is published on. Use 127.0.0.1 to allow access from this machine only."
  type        = string
  default     = "0.0.0.0"
}

variable "logstash_bind_ip" {
  description = "Host IP that the Logstash Beats input (5044) is published on. Use 0.0.0.0 to accept Beats from other machines."
  type        = string
  default     = "127.0.0.1"
}

variable "elasticsearch_url" {
  description = "URL Terraform uses to reach Elasticsearch for managing users and roles."
  type        = string
  default     = "http://localhost:9200"
}

variable "kibana_url" {
  description = "URL Terraform uses to reach Kibana for managing data views."
  type        = string
  default     = "http://localhost:5601"
}

# ----- Data sources -----

variable "demo_logs_dir" {
  description = "Host directory that Filebeat reads demo nginx logs from. Defaults to demo-logs/ in this repository."
  type        = string
  default     = null
}

# ----- Secrets (generated automatically when left unset) -----

variable "elastic_password" {
  description = "Password for the built-in elastic superuser. Generated if null. Elasticsearch only applies it when the data volume is first created; see the runbook to change it later."
  type        = string
  sensitive   = true
  default     = null

  validation {
    condition     = var.elastic_password == null || can(regex(local.password_regex, var.elastic_password))
    error_message = "elastic_password must be 12-128 characters from A-Z a-z 0-9 . _ ~ ! @ # % ^ * + = -"
  }
}

variable "kibana_system_password" {
  description = "Password for the built-in kibana_system user. Generated if null."
  type        = string
  sensitive   = true
  default     = null

  validation {
    condition     = var.kibana_system_password == null || can(regex(local.password_regex, var.kibana_system_password))
    error_message = "kibana_system_password must be 12-128 characters from A-Z a-z 0-9 . _ ~ ! @ # % ^ * + = -"
  }
}

variable "ingest_writer_password" {
  description = "Password for the least-privilege ingest_writer user used by Logstash and Metricbeat. Generated if null."
  type        = string
  sensitive   = true
  default     = null

  validation {
    condition     = var.ingest_writer_password == null || can(regex(local.password_regex, var.ingest_writer_password))
    error_message = "ingest_writer_password must be 12-128 characters from A-Z a-z 0-9 . _ ~ ! @ # % ^ * + = -"
  }
}

variable "kibana_encryption_keys" {
  description = "Kibana encryption keys (security, encrypted_saved_objects, reporting), each 32+ characters. They must stay the same across restarts. Generated if null."
  type = object({
    security                = string
    encrypted_saved_objects = string
    reporting               = string
  })
  sensitive = true
  default   = null

  validation {
    condition = var.kibana_encryption_keys == null || alltrue([
      for key in values(var.kibana_encryption_keys) : length(key) >= 32
    ])
    error_message = "Every Kibana encryption key must be at least 32 characters long."
  }
}
