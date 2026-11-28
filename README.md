# Terraform-Managed ELK Observability Platform

<p align="center">
  <img src="https://img.shields.io/badge/IaC-Terraform_1.17-623CE4?logo=terraform&logoColor=white" />
  <img src="https://img.shields.io/badge/Elastic_Stack-9.5-005571?logo=elastic&logoColor=white" />
  <img src="https://img.shields.io/badge/Containers-Docker-2496ED?logo=docker&logoColor=white" />
  <img src="https://img.shields.io/badge/CI-GitHub_Actions-2088FF?logo=githubactions&logoColor=white" />
  <img src="https://img.shields.io/badge/Security-Checkov-green" />
  <img src="https://img.shields.io/badge/License-MIT-yellow" />
</p>

<p align="center">
  Built and maintained by <a href="https://www.linkedin.com/in/tim-heverin/"><strong>Timothy Heverin</strong></a> · <a href="https://github.com/dj-3dub">GitHub</a> · <a href="https://www.linkedin.com/in/tim-heverin/">LinkedIn</a>
</p>

## Overview

A single-node observability platform (Elasticsearch, Logstash, Kibana, Filebeat, and Metricbeat) deployed on Docker and managed entirely by Terraform.

Terraform does more than start containers. It also configures the stack:

* **Containers, network, and volumes** through the `kreuzwerker/docker` provider.
* **Users and roles** through the official `elastic/elasticstack` provider. Kibana signs in as `kibana_system`. Logstash and Metricbeat use a least-privilege `ingest_writer` account instead of the `elastic` superuser.
* **Kibana data views** so Discover works on first login.
* **Secrets** are generated automatically with the `random` provider, so a deploy works with no configuration at all.

The project covers the practices you'd expect in Platform Engineering and SRE work: module design, input validation, offline tests with mocked providers, linting, security scanning, health checks, CI, automated dependency updates, and operational runbooks.

### Demo

<p align="center">
  <img src="docs/screenshots/kibana-walkthrough.gif" width="900" alt="Walkthrough: signing in to Kibana, browsing parsed nginx logs in Discover, opening a document, viewing host metrics, and listing the lab's data streams">
</p>

Recorded on a fresh deploy: sign in, browse the parsed nginx access logs in Discover, open a document to see its ECS fields, view host metrics from Metricbeat, then list the data streams the lab writes to. More stills are under [Screenshots](#screenshots).

---

## Architecture

<p align="center">
  <img src="docs/architecture.png" width="900" alt="Architecture diagram">
</p>

| Component | Version | Purpose |
| --- | --- | --- |
| Elasticsearch | 9.5.7 | Storage, indexing, and search. Published on `127.0.0.1:9200` |
| Kibana | 9.5.7 | Visualization and analysis on port 5601 |
| Logstash | 9.5.7 | Parses nginx logs into ECS fields and adds GeoIP and user-agent data |
| Filebeat | 9.5.7 | Ships Docker container logs and nginx access logs to Logstash |
| Metricbeat | 9.5.7 | Host and Docker metrics, written directly to Elasticsearch |
| Terraform | 1.17 (≥ 1.9 supported) | Provisioning and configuration |

### Data flow

| Source | Path | Destination |
| --- | --- | --- |
| Docker container logs | Filebeat → Logstash | `logs-docker.container-lab` |
| nginx access logs (`/var/log/nginx` and `demo-logs/nginx`) | Filebeat → Logstash (grok, date, GeoIP, user agent) | `logs-nginx.access-lab` |
| Host and container metrics | Metricbeat | `metricbeat-9.5.7` |

All three are data streams, so Elasticsearch's built-in lifecycle policies roll them over and expire them automatically.

---

## Screenshots

All screenshots come from a fresh `./deploy.sh` run with demo traffic from `scripts/generate-nginx-logs.sh`. Nothing in Kibana was set up by hand.

### One-command deploy

`./deploy.sh` checks the prerequisites, runs `terraform apply`, and prints the login details. The Terraform plan output is trimmed and the generated password is masked.

<p align="center"><img src="docs/screenshots/01-deploy.png" width="760" alt="deploy.sh output: prerequisite checks, Terraform apply complete with 24 resources, and Kibana access details"></p>

### nginx access logs in Discover

The `nginx access logs` data view is created by Terraform, so Discover works on first login. Logstash has already split each raw line into ECS fields: client address, method, URL, status, bytes, and user agent.

<p align="center"><img src="docs/screenshots/02-kibana-discover-nginx.png" width="900" alt="Kibana Discover showing nginx access logs with parsed ECS columns and a histogram"></p>

### A parsed document

The original log line next to the structured `http.*` fields the Logstash grok, date, and user-agent filters produce.

<p align="center"><img src="docs/screenshots/03-kibana-parsed-document.png" width="900" alt="Kibana document flyout showing event.original alongside parsed http.request and http.response fields"></p>

### Host metrics from Metricbeat

Metricbeat's system metrics feed Kibana's built-in Hosts view without any extra configuration.

<p align="center"><img src="docs/screenshots/04-kibana-hosts-metrics.png" width="900" alt="Kibana Observability Hosts page showing CPU, load, memory, and disk usage for the lab host"></p>

### Data streams with lifecycle policies

The lab's three data streams (`logs-docker.container-lab`, `logs-nginx.access-lab`, and `metricbeat-9.5.7`) are listed with Elastic's own system streams, each managed by an ILM policy. Health is yellow because this is a single node with no replicas.

<p align="center"><img src="docs/screenshots/05-kibana-data-streams.png" width="900" alt="Kibana Index Management listing data streams, including the lab's logs and metricbeat streams with ILM policies"></p>

### Least-privilege ingest role

`ingest_writer`, managed by Terraform, can create documents in `logs-*-*` and `metricbeat-*` but can't read them. Logstash and Metricbeat use it instead of the `elastic` superuser.

<p align="center"><img src="docs/screenshots/06-kibana-ingest-writer-role.png" width="900" alt="Kibana role editor for ingest_writer showing write-only index privileges on logs-*-* and metricbeat-*"></p>

### Smoke check and offline tests

`make smoke` checks every container, cluster health, Kibana, and that data is arriving in each data stream. `make test` runs the Terraform tests with mocked providers.

<p align="center"><img src="docs/screenshots/07-smoke-check-and-tests.png" width="760" alt="make smoke showing 10 of 10 checks passed, and make test showing 7 Terraform tests passed"></p>

---

## Repository structure

```text
.
├── .github/
│   ├── dependabot.yml           # weekly provider and Action updates
│   └── workflows/terraform-ci.yml
├── demo-logs/nginx/             # demo access logs that Filebeat reads
├── docs/
│   ├── architecture.{dot,png,svg}
│   ├── runbooks/troubleshooting.md
│   └── screenshots/             # README screenshots and demo GIF
├── scripts/
│   ├── generate-nginx-logs.sh   # demo traffic generator
│   ├── smoke_check.py           # end-to-end health and data check
│   └── terraform.sh             # runs local Terraform, or the container if not installed
├── terraform/
│   ├── main.tf  providers.tf  secrets.tf  variables.tf  outputs.tf
│   ├── terraform.tfvars.example
│   ├── tests/stack.tftest.hcl   # offline tests with mocked providers
│   └── modules/elk-stack/
│       ├── elasticsearch.tf  kibana.tf  logstash.tf  beats.tf
│       ├── security.tf          # users and roles
│       └── config/              # Logstash pipeline and Beats configs
├── .terraform-version           # Terraform version for the container and CI
├── .tflint.hcl                  # TFLint rules
├── CHANGELOG.md
├── LICENSE                      # MIT
├── deploy.sh                    # one-command deploy: prerequisite checks + terraform apply
├── Makefile                     # optional shortcuts for operations and checks
└── VERSION
```

---

## Deployment

### Prerequisites

The only requirement is **Docker Engine on a Linux host**, such as a physical machine or a VM. Terraform and `make` are optional. WSL 2 with Docker Engine installed inside the Linux distribution should also work, but hasn't been tested.

`./deploy.sh` checks everything else before it deploys and tells you how to fix anything that's missing:

| Check | What it does if it fails |
| --- | --- |
| Linux host | Explains why (Filebeat and Metricbeat read Linux host paths) |
| Docker installed, running, and usable by your user | Shows the install link or the exact command to fix it |
| `vm.max_map_count` ≥ 262144 (needed by Elasticsearch) | Offers to set it with `sudo`, and keeps it after reboots |
| About 6 GB of free memory | Warns, and says how to lower the JVM heap sizes |
| Ports 5601, 9200, and 5044 free | Names the ports that are in use |
| Terraform | Uses your installed copy, or runs the official `hashicorp/terraform` container |

### Quick start

```bash
git clone https://github.com/dj-3dub/elk-lab-terraform.git
cd elk-lab-terraform

./deploy.sh                        # check, deploy, and print the Kibana URL and password
scripts/generate-nginx-logs.sh     # write 500 demo nginx log lines for Filebeat
```

Open the Kibana URL it prints and sign in as `elastic`. The first deploy downloads about 3 GB of images and takes a few minutes.

```bash
./deploy.sh status                 # container status and login details
./deploy.sh down                   # remove the lab and its data
```

### Configuration (optional)

Every variable has a working default. To change any of them:

```bash
cp terraform/terraform.tfvars.example terraform/terraform.tfvars
```

Then run `./deploy.sh` again to apply the changes.

| Variable | Default | Notes |
| --- | --- | --- |
| `project_name` | `elk-lab` | Prefix for every container, network, and volume |
| `stack_version` | `9.5.7` | Must be an exact version |
| `domain` | none | Optional DNS name for the lab. Kibana uses it in share and report links. Without it, links use the address you browsed to |
| `elasticsearch_bind_ip` | `127.0.0.1` | Set `0.0.0.0` to expose Elasticsearch to the network |
| `logstash_bind_ip` | `127.0.0.1` | Set `0.0.0.0` to accept Beats from other machines |
| `kibana_bind_ip` | `0.0.0.0` | Set `127.0.0.1` to allow Kibana access from this machine only |
| `es_java_opts`, `logstash_java_opts` | 2 GB, 1 GB | JVM heap sizes |
| `elastic_password`, `kibana_system_password`, `ingest_writer_password`, `kibana_encryption_keys` | generated | Set them to use your own values |

Kibana is served over plain HTTP. That's fine on a lab network or from the same machine, but don't expose port 5601 to networks you don't trust. Set `kibana_bind_ip = "127.0.0.1"` to keep it local.

### Running Terraform yourself

`deploy.sh` and the Make targets call Terraform through `scripts/terraform.sh`. It uses your local `terraform` if it's on the `PATH`. Otherwise it runs `hashicorp/terraform`, pinned to the version in `.terraform-version`, which is the same version CI uses. You can use it for any Terraform command:

```bash
scripts/terraform.sh output
scripts/terraform.sh plan
TF_USE_DOCKER=always scripts/terraform.sh plan   # force the container even if Terraform is installed
```

The container uses host networking so Terraform can reach Elasticsearch and Kibana on `localhost`. It mounts the repository at the same path so bind mounts resolve correctly, and it runs as your user so state files stay yours. `TF_VAR_*` environment variables are passed through.

---

## Make targets

`make` is optional. `./deploy.sh` covers deploying and removing the lab. Every target that needs a tool (Terraform, TFLint, Checkov, Graphviz) uses your local install if there is one, and otherwise runs it from a container.

```text
make help              list every target
make up / make down    same as ./deploy.sh / ./deploy.sh down
make status            container status and health
make smoke             end-to-end check, including data in every data stream (needs Python 3)
make logs              recent logs from every container
make check             every check CI runs (fmt-check, validate, test, lint, scan); changes no files
make demo-logs-follow  keep generating live traffic
```

---

## Testing and CI

`terraform test` runs offline: the Docker, elasticstack, and random providers are mocked. The tests cover:

* the full stack and its outputs with default settings
* a custom project name and domain
* overriding the generated secrets
* input validation, which rejects shell-unsafe passwords, short encryption keys, floating versions such as `latest`, and domains written as URLs

GitHub Actions runs on every push and pull request:

| Job | Checks |
| --- | --- |
| Terraform | `fmt -check`, `validate`, `test`, TFLint (recommended preset plus documentation and naming rules) |
| Security | Checkov: committed-secret detection, GitHub Actions hardening, and Terraform checks. Fails the build on findings |
| Scripts | ShellCheck and a Python syntax check |

`make check` runs the same checks locally.

Dependabot opens weekly pull requests for new Terraform provider and GitHub Action versions. The Elastic Stack version is the `stack_version` variable, so you update that by hand.

---

## Security considerations

* **No secrets in the repository or in config files.** Passwords and Kibana keys are generated by Terraform and passed to containers as environment variables. The Logstash pipeline and Beats configs read their credentials from the environment.
* **Least privilege.** Logstash and Metricbeat use `ingest_writer`, which can only write to `logs-*-*` and `metricbeat-*`, and can't read any data.
* **Localhost by default.** Elasticsearch and Logstash are published on `127.0.0.1` only.
* **Input validation** rejects weak or shell-unsafe secrets and floating image versions.
* **Read-only host mounts** for every Beats bind mount.
* **Log rotation** on every container (10 MB × 3 files).

Terraform state contains the generated secrets. Keep `terraform/terraform.tfstate` private (it's git-ignored), or use a remote backend with encryption.

For production you'd also want TLS for Kibana and between the components, API-key authentication for the Beats, and a multi-node cluster.

---

## Upgrading

Change `stack_version` in `terraform/terraform.tfvars` and run `./deploy.sh`. Terraform replaces the containers and keeps the Elasticsearch data volume.

Elasticsearch can only move forward one major version at a time. To get from an 8.x data volume to 9.x you have to upgrade to 8.19 first. For a lab it's usually simpler to start fresh: `./deploy.sh down`, then `./deploy.sh`.

---

## Operations runbook

[`docs/runbooks/troubleshooting.md`](docs/runbooks/troubleshooting.md) covers health checks, Kibana start-up problems, ingestion failures, password rotation, and rebuilding the lab.

---

## Cleanup

```bash
./deploy.sh down
```

This removes the containers, the network, and the Elasticsearch data volume. Images are kept locally so a rebuild is fast. Remove them with `docker image prune -a` if you want the disk space back.

---

## License

This project is licensed under the [MIT License](LICENSE).

The license covers this repository's own code and documentation. The software it deploys is downloaded from the vendors when you run it and keeps its own license: the Elastic Stack images (Elastic License 2.0 / AGPL / SSPL) and Terraform (Business Source License).

---

## Author

**Timothy Heverin**

Infrastructure Engineering | Platform Engineering | Observability | Automation | Terraform | Linux | Cloud

<p>
  <a href="https://www.linkedin.com/in/tim-heverin/"><img src="https://img.shields.io/badge/LinkedIn-Tim_Heverin-0A66C2?logo=linkedin&logoColor=white" alt="LinkedIn: Tim Heverin" /></a>
  <a href="https://github.com/dj-3dub"><img src="https://img.shields.io/badge/GitHub-dj--3dub-181717?logo=github&logoColor=white" alt="GitHub: dj-3dub" /></a>
</p>

Questions, feedback, or opportunities: reach out on [LinkedIn](https://www.linkedin.com/in/tim-heverin/).
