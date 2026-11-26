# ELK Observability Platform - operational Makefile
#
# Optional: ./deploy.sh does the essentials without make. Every target that
# needs a tool (Terraform, TFLint, Checkov, Graphviz) uses the local install if
# there is one, and otherwise runs it from a container, so Docker is enough.
#
# Recipes are indented with tabs.

SHELL := /bin/bash

# Local terraform if installed, otherwise the hashicorp/terraform container.
TF := scripts/terraform.sh

# Tool versions for the container fallbacks. Keep in step with CI.
TFLINT_VERSION  := v0.66.0
CHECKOV_VERSION := 3.4.11
CHECKOV_FLAGS   := --framework terraform,secrets,github_actions --quiet --compact \
                   --skip-path terraform/.terraform --skip-path 'terraform\.tfstate'

# Container prefix from Terraform state (falls back to the default before the
# first deploy). Evaluated only by the targets that use it.
PROJECT = $(or $(shell $(TF) output -raw project_name 2>/dev/null),elk-lab)

.DEFAULT_GOAL := help

.PHONY: help init fmt fmt-check validate test lint scan check \
	plan up apply down destroy \
	status logs restart smoke password output \
	demo-logs demo-logs-follow docs clean

help: ## Show this help
	@grep -hE '^[a-zA-Z_-]+:.*?## ' $(MAKEFILE_LIST) | \
		awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-18s\033[0m %s\n", $$1, $$2}'

# ----- Deploy -----

up: ## Check prerequisites and deploy the stack (same as ./deploy.sh; alias: apply)
	@./deploy.sh

apply: up

down: ## Remove the stack, including the Elasticsearch data volume (alias: destroy)
	@./deploy.sh down

destroy: down

plan: ## Show what a deploy would change
	$(TF) plan

# ----- Quality checks -----

init: ## Initialize Terraform and download providers
	$(TF) init

fmt: ## Format Terraform files (rewrites them)
	$(TF) fmt -recursive

fmt-check: ## Check Terraform formatting without changing files
	$(TF) fmt -check -recursive

validate: ## Validate the Terraform configuration
	$(TF) validate

test: ## Run the offline Terraform tests (mocked providers)
	$(TF) test

lint: ## Run TFLint (local install or container)
	@if command -v tflint >/dev/null 2>&1; then \
		tflint --chdir=terraform --config="$(CURDIR)/.tflint.hcl" --init && \
		tflint --chdir=terraform --config="$(CURDIR)/.tflint.hcl" --recursive; \
	else \
		docker run --rm -v "$(CURDIR):/data:ro" -w /data/terraform \
			-e GITHUB_TOKEN --entrypoint sh ghcr.io/terraform-linters/tflint:$(TFLINT_VERSION) \
			-c 'tflint --init --config=/data/.tflint.hcl >/dev/null && tflint --recursive --config=/data/.tflint.hcl'; \
	fi

scan: ## Run Checkov with the same checks as CI (local install or container)
	@if command -v checkov >/dev/null 2>&1; then \
		checkov -d . $(CHECKOV_FLAGS); \
	else \
		docker run --rm -v "$(CURDIR):/repo:ro" -w /repo \
			bridgecrew/checkov:$(CHECKOV_VERSION) -d /repo $(CHECKOV_FLAGS); \
	fi

check: fmt-check validate test lint scan ## Run every check CI runs, without changing files

# ----- Operations -----

status: ## Show container status and health
	@docker ps -a --filter "name=^$(PROJECT)-" --format "table {{.Names}}\t{{.Status}}\t{{.Ports}}"

logs: ## Show the last 60 log lines from each container
	@for c in $$(docker ps -a --filter "name=^$(PROJECT)-" --format '{{.Names}}'); do \
		echo ""; echo "===== $$c ====="; docker logs "$$c" --tail=60 2>&1; \
	done

restart: ## Restart every stack container
	@docker ps -aq --filter "name=^$(PROJECT)-" | xargs -r docker restart

smoke: ## End-to-end check: container health, cluster health, Kibana, and data in every data stream
	@python3 scripts/smoke_check.py

password: ## Print the elastic user's password
	@$(TF) output -raw elastic_password; echo

output: ## Show Terraform outputs
	$(TF) output

# ----- Demo data -----

demo-logs: ## Write 500 demo nginx log lines spread over the last hour
	@scripts/generate-nginx-logs.sh

demo-logs-follow: ## Write demo logs, then keep adding one line per second
	@scripts/generate-nginx-logs.sh -f

# ----- Docs and cleanup -----

docs: ## Regenerate the architecture diagrams (local Graphviz or container)
	@if command -v dot >/dev/null 2>&1; then \
		dot -Tpng -Gdpi=150 docs/architecture.dot -o docs/architecture.png && \
		dot -Tsvg docs/architecture.dot -o docs/architecture.svg; \
	else \
		docker run --rm -v "$(CURDIR)/docs:/docs" debian:stable-slim sh -c \
			'apt-get update -qq >/dev/null && apt-get install -y -qq graphviz fonts-dejavu-core >/dev/null 2>&1 && \
			 dot -Tpng -Gdpi=150 /docs/architecture.dot -o /docs/architecture.png && \
			 dot -Tsvg /docs/architecture.dot -o /docs/architecture.svg && \
			 chown $(shell id -u):$(shell id -g) /docs/architecture.png /docs/architecture.svg'; \
	fi
	@echo "Architecture diagrams regenerated."

clean: ## Remove the Terraform cache and generated demo logs (keeps state)
	rm -rf terraform/.terraform
	rm -f demo-logs/nginx/access.log*
