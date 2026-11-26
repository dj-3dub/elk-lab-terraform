terraform {
  required_version = ">= 1.9.0"

  required_providers {
    docker = {
      source  = "kreuzwerker/docker"
      version = "~> 4.7"
    }
    elasticstack = {
      source  = "elastic/elasticstack"
      version = "~> 0.17"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.9"
    }
  }
}

provider "docker" {
  host = var.docker_host
}

# Manages users, roles, and Kibana data views once the containers are healthy.
# The endpoints are static, so the provider can be configured before the
# containers exist; resources that use it depend on the containers being healthy.
provider "elasticstack" {
  elasticsearch {
    endpoints = [var.elasticsearch_url]
    username  = "elastic"
    password  = local.elastic_password
  }

  kibana {
    endpoints = [var.kibana_url]
    username  = "elastic"
    password  = local.elastic_password
  }
}
