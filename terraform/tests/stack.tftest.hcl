# Offline tests: every provider is mocked, so these run in CI without Docker
# or a running Elastic Stack.  Run with: terraform test

mock_provider "docker" {}
mock_provider "elasticstack" {}
mock_provider "random" {
  mock_resource "random_password" {
    defaults = {
      result = "mock-generated-secret-0123456789abcdef"
    }
  }
}

run "defaults_deploy_full_stack" {
  command = apply

  assert {
    condition     = length(output.containers) == 5
    error_message = "Expected the five Elastic Stack containers."
  }

  assert {
    condition     = contains(output.containers, "elk-lab-es01")
    error_message = "Container names should be prefixed with project_name."
  }

  assert {
    condition     = output.kibana_url == "http://localhost:5601"
    error_message = "Without a domain, the Kibana URL should be localhost."
  }

  assert {
    condition     = module.elk.kibana_public_url == null
    error_message = "Without a domain, Kibana's public base URL should be left unset."
  }

  assert {
    condition     = output.project_name == "elk-lab"
    error_message = "project_name should be exposed for the Makefile and deploy.sh."
  }

  assert {
    condition     = output.elasticsearch_url == "http://127.0.0.1:9200"
    error_message = "Elasticsearch should be published on localhost only by default."
  }

  assert {
    condition     = nonsensitive(output.elastic_password) == "mock-generated-secret-0123456789abcdef"
    error_message = "The generated elastic password should be used when none is supplied."
  }
}

run "custom_project_and_domain" {
  command = apply

  variables {
    project_name = "demo"
    domain       = "logs.example.internal"
  }

  assert {
    condition     = alltrue([for name in output.containers : startswith(name, "demo-")])
    error_message = "Every container should use the custom project_name prefix."
  }

  assert {
    condition     = output.kibana_url == "http://logs.example.internal:5601"
    error_message = "Kibana URL should follow the custom domain."
  }

  assert {
    condition     = module.elk.kibana_public_url == "http://logs.example.internal:5601"
    error_message = "A custom domain should become Kibana's public base URL."
  }
}

run "supplied_password_is_used" {
  command = apply

  variables {
    # checkov:skip=CKV_SECRET_6: test fixture, not a real credential
    elastic_password = "Lab-Password-123"
  }

  assert {
    condition     = nonsensitive(output.elastic_password) == "Lab-Password-123"
    error_message = "A supplied elastic_password should override the generated one."
  }
}

run "rejects_shell_unsafe_password" {
  command = plan

  variables {
    elastic_password = "has spaces and $dollar"
  }

  expect_failures = [var.elastic_password]
}

run "rejects_short_encryption_key" {
  command = plan

  variables {
    kibana_encryption_keys = {
      security                = "too-short"
      encrypted_saved_objects = "0123456789abcdef0123456789abcdef"
      reporting               = "0123456789abcdef0123456789abcdef"
    }
  }

  expect_failures = [var.kibana_encryption_keys]
}

run "rejects_floating_stack_version" {
  command = plan

  variables {
    stack_version = "latest"
  }

  expect_failures = [var.stack_version]
}

run "rejects_domain_with_scheme" {
  command = plan

  variables {
    domain = "http://elk.example.internal"
  }

  expect_failures = [var.domain]
}
