# ELK Observability Platform Troubleshooting Runbook

Commands assume the default `project_name` of `elk-lab` and are run from the repository root. `scripts/terraform.sh` runs Terraform whether or not it is installed (see the README). The `make` commands are optional shortcuts.

Every Elasticsearch and Kibana API call needs credentials. Load them once per shell:

```bash
export ELASTIC_PASSWORD="$(scripts/terraform.sh output -raw elastic_password)"
```

## 1. Quick health check

```bash
scripts/smoke_check.py      # or: make smoke
```

This checks that every container is running and healthy, that the cluster is green or yellow, that Kibana reports `available`, and that documents have arrived in each data stream. Start with whichever check fails.

`yellow` is normal for some indices on a single node, because their replicas have nowhere to go.

## 2. Containers

```bash
./deploy.sh status
docker logs elk-lab-es01 --tail=100
docker logs elk-lab-kibana --tail=100
docker logs elk-lab-logstash --tail=100
docker logs elk-lab-filebeat --tail=100
docker logs elk-lab-metricbeat --tail=100
```

To see why a health check is failing:

```bash
docker inspect elk-lab-kibana --format '{{json .State.Health}}' | python3 -m json.tool
```

## 3. Elasticsearch

```bash
curl -s -u "elastic:$ELASTIC_PASSWORD" "http://localhost:9200/_cluster/health?pretty"
curl -s -u "elastic:$ELASTIC_PASSWORD" "http://localhost:9200/_cat/indices/logs-*,metricbeat-*?v&expand_wildcards=all"
curl -s -u "elastic:$ELASTIC_PASSWORD" "http://localhost:9200/_cluster/allocation/explain?pretty"  # when red/yellow
```

### Elasticsearch exits right after starting

| Log message | Fix |
| --- | --- |
| `max virtual memory areas vm.max_map_count [65530] is too low` | `sudo sysctl -w vm.max_map_count=262144`, and add it to `/etc/sysctl.d/` to make it permanent |
| `memory locking requested ... but memory is not locked` | The Docker daemon must allow `memlock`. The container already sets `ulimit memlock=-1` |
| Exit code 137 | Out of memory. Lower `es_java_opts`, or free memory on the host |
| `cannot upgrade a node from version [8.x]` | The data volume is from an older major version. See *Upgrading* in the README |

### Disk watermarks

If indices turn read-only (`index.blocks.read_only_allow_delete`), the host disk is over 95% full. Free some space, then:

```bash
curl -s -u "elastic:$ELASTIC_PASSWORD" -X PUT "http://localhost:9200/_all/_settings" \
  -H 'Content-Type: application/json' -d '{"index.blocks.read_only_allow_delete": null}'
```

## 4. Kibana

```bash
curl -s -u "elastic:$ELASTIC_PASSWORD" http://localhost:5601/api/status | python3 -m json.tool | head -20
```

### "Kibana server is not ready yet"

This is normal for the first 1-2 minutes after a start. If it lasts longer:

1. Check that Elasticsearch is healthy (section 3).
2. Look for `security_exception` / `unable to authenticate user [kibana_system]` in the Kibana logs. That means the `kibana_system` password in Elasticsearch doesn't match the container's. Run `./deploy.sh` to set it again.

### Can't sign in

Sign in as `elastic` with the password that `./deploy.sh status` prints.

## 5. Ingestion

### No container logs or nginx logs

```bash
# Is Filebeat shipping? Look for "Connection to backoff(async(tcp://logstash:5044)) established".
docker logs elk-lab-filebeat 2>&1 | grep -i logstash | tail -5

# Is Logstash receiving and writing? Check in/out counts and failures.
docker exec elk-lab-logstash curl -s http://127.0.0.1:9600/_node/stats/pipelines/main | python3 -m json.tool | grep -E '"(in|out|failures)"'

# Is Logstash being rejected by Elasticsearch? Look for 401, 403, or "Could not index event".
docker logs elk-lab-logstash 2>&1 | grep -E 'WARN|ERROR' | tail -20
```

### nginx documents tagged `_grokparsefailure`

The line isn't in combined log format. Compare it with a line from `scripts/generate-nginx-logs.sh`.

### `_geoip_lookup_failure` tags

These are expected for private addresses (10.x, 172.16-31.x, 192.168.x). Only public addresses resolve to a location.

### No metrics

```bash
docker logs elk-lab-metricbeat 2>&1 | grep -E '"log.level":"error"' | tail -5
```

`Error fetching data for metricset system.process: non fatal error; reporting partial metrics: error fetching PID metrics for N processes` is expected. Docker's default AppArmor profile stops the container reading host processes' I/O counters, while CPU and memory per process are still collected. See the comment in `beats.tf` if you want to remove it.

A `403` / `action [indices:...] is unauthorized for user [ingest_writer]` error means the role is missing a privilege. Update `security.tf` and run `./deploy.sh`.

### Generate test traffic

```bash
scripts/generate-nginx-logs.sh      # 500 lines over the last hour
scripts/generate-nginx-logs.sh -f   # plus one line per second
```

## 6. Rotating passwords

Generated passwords live in Terraform state. To rotate one, replace it and apply:

```bash
scripts/terraform.sh apply -replace='random_password.ingest_writer'
```

Terraform updates the user in Elasticsearch and recreates the containers that use the password. The same works for `random_password.kibana_system`.

The `elastic` password works differently. Elasticsearch only reads `ELASTIC_PASSWORD` when the data volume is first created, and Terraform signs in as `elastic` to manage everything else. To change it on a running lab:

1. Change it in Elasticsearch:

   ```bash
   curl -s -u "elastic:$ELASTIC_PASSWORD" -X POST http://localhost:9200/_security/user/elastic/_password \
     -H 'Content-Type: application/json' -d '{"password":"NEW_PASSWORD"}'
   ```

2. Set `elastic_password = "NEW_PASSWORD"` in `terraform/terraform.tfvars` and run `./deploy.sh`.

Or rebuild the lab (section 7), which applies a new password to a fresh volume.

Don't rotate `random_password.kibana_key[...]`. Kibana's encryption keys have to stay stable, or saved objects it has already encrypted can't be read.

If you set passwords in `terraform.tfvars` instead, change the value there and run `./deploy.sh`.

## 7. Rebuilding the lab

```bash
./deploy.sh down   # removes containers, network, and the data volume
./deploy.sh
```

To recreate only the containers and keep the data:

```bash
scripts/terraform.sh apply -replace='module.elk.docker_container.kibana'
```
