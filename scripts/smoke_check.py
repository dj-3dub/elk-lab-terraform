#!/usr/bin/env python3
"""End-to-end smoke check for a deployed ELK lab.

Reads the container list, URLs, and elastic password from `terraform output`
(through scripts/terraform.sh, so a local Terraform install is optional),
then checks that every container is healthy, Elasticsearch and Kibana answer
authenticated requests, and data has arrived in each data stream.

Usage: scripts/smoke_check.py
       ELASTIC_PASSWORD can be set to skip reading it from Terraform.
"""

import argparse
import base64
import json
import os
import shutil
import subprocess
import sys
from pathlib import Path
from urllib.error import HTTPError, URLError
from urllib.request import Request, urlopen

REPO_ROOT = Path(__file__).resolve().parent.parent
TERRAFORM = str(REPO_ROOT / "scripts" / "terraform.sh")

# Index patterns that should contain documents once the stack has run for a minute.
DATA_STREAMS = {
    "container logs": "logs-docker.container-*",
    "nginx access logs": "logs-nginx.access-*",
    "metrics": "metricbeat-*",
}

results = []


def report(ok, message):
    status = "PASS" if ok else "FAIL"
    print(f"[{status}] {message}")
    results.append(ok)
    return ok


def terraform_output(name, raw=False):
    cmd = [TERRAFORM, "output"]
    cmd += ["-raw", name] if raw else ["-json", name]
    result = subprocess.run(cmd, text=True, capture_output=True)
    if result.returncode != 0:
        return None
    return result.stdout if raw else json.loads(result.stdout)


def http_get(url, password):
    token = base64.b64encode(f"elastic:{password}".encode()).decode()
    req = Request(url, headers={"Authorization": f"Basic {token}", "User-Agent": "elk-lab-smoke-check"})
    with urlopen(req, timeout=10) as response:
        return response.status, json.loads(response.read().decode())


def check_containers(names):
    result = subprocess.run(
        ["docker", "inspect", "--format", "{{.Name}} {{.State.Status}} {{if .State.Health}}{{.State.Health.Status}}{{else}}none{{end}}", *names],
        text=True,
        capture_output=True,
    )
    states = {}
    for line in result.stdout.splitlines():
        name, status, health = line.split()
        states[name.lstrip("/")] = (status, health)

    for name in names:
        status, health = states.get(name, ("missing", "none"))
        ok = status == "running" and health in {"healthy", "none"}
        detail = status if health == "none" else f"{status}, {health}"
        report(ok, f"container {name}: {detail}")


def check_elasticsearch(es_url, password):
    try:
        _, health = http_get(f"{es_url}/_cluster/health", password)
        report(health["status"] in {"green", "yellow"}, f"Elasticsearch cluster health: {health['status']}")
    except (HTTPError, URLError, OSError) as exc:
        report(False, f"Elasticsearch unreachable at {es_url}: {exc}")
        return

    for label, pattern in DATA_STREAMS.items():
        try:
            _, body = http_get(f"{es_url}/{pattern}/_count", password)
            count = body.get("count", 0)
            report(count > 0, f"{label} ({pattern}): {count} documents")
        except HTTPError as exc:
            report(False, f"{label} ({pattern}): HTTP {exc.code}")


def check_kibana(kibana_url, password):
    try:
        _, status = http_get(f"{kibana_url}/api/status", password)
        level = status["status"]["overall"]["level"]
        report(level == "available", f"Kibana status: {level}")
    except (HTTPError, URLError, OSError, KeyError) as exc:
        report(False, f"Kibana status check failed at {kibana_url}: {exc}")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--kibana-url", default="http://localhost:5601")
    args = parser.parse_args()

    print("ELK Lab Smoke Check")
    print("=" * 40)

    if not shutil.which("docker"):
        report(False, "command not found: docker")
        return 1

    containers = terraform_output("containers")
    es_url = terraform_output("elasticsearch_url")
    password = os.environ.get("ELASTIC_PASSWORD") or terraform_output("elastic_password", raw=True)

    if not containers or not password:
        report(False, "no Terraform outputs found; run `make up` first")
        return 1

    check_containers(containers)
    check_elasticsearch(es_url, password)
    check_kibana(args.kibana_url, password)

    print("=" * 40)
    print(f"Result: {sum(results)}/{len(results)} checks passed")
    return 0 if all(results) else 1


if __name__ == "__main__":
    sys.exit(main())
