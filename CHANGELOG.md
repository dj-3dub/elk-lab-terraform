# Changelog

## 0.2.0 - 2026-11-26

### Upgraded

* Elastic Stack 8.15.0 → **9.5.7** (Elasticsearch, Kibana, Logstash, Filebeat, Metricbeat)
* Terraform 1.6.6 → **1.17.2** in CI (1.9 or newer required)
* `kreuzwerker/docker` provider 3.x → **4.7**
* Added `elastic/elasticstack` **0.17** and `hashicorp/random` **3.9**; removed `hashicorp/local` and `hashicorp/null`
* GitHub Actions: `checkout` v7, `setup-terraform` v4, `setup-tflint` v6

### Fixed

* Kibana couldn't authenticate. `KIBANA_PASSWORD` on the Elasticsearch container is ignored, so the `kibana_system` password was never set. Terraform now sets it through the security API.
* Every Logstash write failed, because the output referenced an ingest pipeline (`nginx_access_enrich`) that was never created.
* nginx parsing never ran. It checked `[fileset][module]`, a field Filebeat 8+ doesn't produce.
* Container logs were written to the nginx index. They now go to their own data stream.
* The date pattern used `YYYY` (week year) instead of `yyyy`.
* CI ran Terraform in the repository root, which has no configuration, so it validated nothing.
* The demo log generator wrote to a file Filebeat never read.
* The Kibana and Elasticsearch health checks didn't reflect real readiness once security was enabled.
* Metricbeat couldn't read host process stats (`permission denied`).

### Changed

* Users, roles, and Kibana data views are now managed by Terraform. Logstash and Metricbeat use a least-privilege `ingest_writer` account instead of `elastic`.
* `domain` is optional and unset by default, so Kibana links work without DNS. Container names come from Terraform state, so a custom `project_name` works everywhere.
* Secrets are generated automatically and validated when supplied. No secrets are written to config files on disk.
* Configs are uploaded into containers instead of being rendered to host files with 0777 permissions.
* Logs are written to data streams (`logs-nginx.access-lab`, `logs-docker.container-lab`) with ECS field names, GeoIP, and user-agent parsing.
* Elasticsearch and the Logstash Beats port listen on localhost by default.
* Container log rotation and Beats health checks.

### Added

* MIT `LICENSE`.
* `./deploy.sh`: one-command deploy that needs only Docker. It checks prerequisites (Linux, Docker access, `vm.max_map_count`, memory, ports), offers to fix `vm.max_map_count`, deploys, and prints the login details.
* `scripts/terraform.sh`: runs Terraform from the official container when it isn't installed locally. The Make targets and smoke check use it, and `.terraform-version` pins the version for both the container and CI.
* Offline `terraform test` suite with mocked providers.
* Dependabot for Terraform providers and GitHub Actions.
* ShellCheck and Python checks in CI.
* `make smoke`: end-to-end check that data reaches every data stream.
* Make targets are optional and work without local tools: `up`/`down` call `deploy.sh`, and `lint`, `scan`, and `docs` fall back to containers. New targets: `fmt-check`, `test`, `smoke`, `password`, `demo-logs`, `demo-logs-follow`. `make check` runs the same checks as CI and no longer rewrites files.

### Removed

* The Caddy reverse proxy. It published no ports, and Kibana was reachable directly anyway, so it added a container without adding security.
* Placeholder screenshots (1×1 images), the empty `docker-compose.yml`, and a stray lock file in the repository root.
