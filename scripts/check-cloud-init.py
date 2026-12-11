#!/usr/bin/env python3
# Fails (exit 1) on any cloud-init error, including recoverable ones (degraded).
# usage: check-cloud-init.py <status.json> <result.json>
#   status.json: output of `cloud-init status --format json`
#   result.json: /run/cloud-init/result.json from the guest
import json
import sys

status = json.load(open(sys.argv[1], encoding="utf-8"))
result = json.load(open(sys.argv[2], encoding="utf-8"))

problems = []
if status.get("status") != "done":
    problems.append(f"cloud-init status is {status.get('status')!r}, expected 'done'")
if status.get("errors"):
    problems.append(f"errors: {status['errors']}")
if status.get("recoverable_errors"):
    problems.append(f"recoverable errors: {status['recoverable_errors']}")

for stage, data in (result.get("v1") or {}).items():
    if isinstance(data, dict) and data.get("errors"):
        problems.append(f"stage {stage} errors: {data['errors']}")

if problems:
    print("cloud-init FAILED:")
    for p in problems:
        print(f"  - {p}")
    sys.exit(1)
print("cloud-init: done, no errors in any stage")
