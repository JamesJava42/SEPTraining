"""
Lambda entrypoint handling two event sources:

1) API Gateway HTTP API (v2) proxy events:
     GET /ping -> simple JSON health response

2) S3 ObjectCreated events on the raw bucket:
     starts the Step Functions state machine, passing the object key.
"""

import json
import os
import time
import boto3

sfn = boto3.client("stepfunctions")
STATE_MACHINE_ARN = os.environ["STATE_MACHINE_ARN"]


def _is_apigw_v2(event: dict) -> bool:
    return event.get("version") == "2.0" and "requestContext" in event and "http" in event["requestContext"]


def _is_s3_event(event: dict) -> bool:
    records = event.get("Records") or []
    return bool(records) and records[0].get("eventSource") == "aws:s3"


def _apigw_response(status: int, body: dict) -> dict:
    return {
        "statusCode": status,
        "headers": {"Content-Type": "application/json"},
        "body": json.dumps(body),
    }


def _handle_apigw(event: dict) -> dict:
    method = event["requestContext"]["http"]["method"]
    path = event.get("rawPath", "/")
    if method == "GET" and path.endswith("/ping"):
        return _apigw_response(200, {
            "status": "ok",
            "service": "hw4-handler",
            "ts": int(time.time()),
        })
    return _apigw_response(404, {"error": "not found", "path": path})


def _handle_s3(event: dict) -> dict:
    started = []
    for record in event["Records"]:
        bucket = record["s3"]["bucket"]["name"]
        key = record["s3"]["object"]["key"]
        execution_name = f"run-{int(time.time())}-{key.replace('/', '_').replace('.', '_')}"[:80]
        resp = sfn.start_execution(
            stateMachineArn=STATE_MACHINE_ARN,
            name=execution_name,
            input=json.dumps({
                "bucket": bucket,
                "objectKey": key,
                "triggeredAt": int(time.time()),
            }),
        )
        started.append({"executionArn": resp["executionArn"], "key": key})
        print(f"Started state machine execution for s3://{bucket}/{key} -> {resp['executionArn']}")
    return {"started": started}


def lambda_handler(event, context):
    print(f"Event: {json.dumps(event)[:1000]}")
    if _is_apigw_v2(event):
        return _handle_apigw(event)
    if _is_s3_event(event):
        return _handle_s3(event)
    # Fallback - direct invoke for manual testing
    return {"status": "unknown_event_type", "received_keys": list(event.keys())}
