#!/usr/bin/env python3
"""
End-to-end test of the upload flow:

    1. Auth with Cognito (USER_PASSWORD_AUTH) to get a JWT
    2. Call <api>/upload/presign?filename=sensors.csv  (passes the JWT)
    3. PUT the CSV directly to S3 with the returned pre-signed URL
    4. (Optional) describe the Step Functions execution that should fire

Requires: boto3, requests, plus a confirmed Cognito user.

Create the user once via console or:
    aws cognito-idp admin-create-user --user-pool-id <id> --username ricky@example.com \\
        --user-attributes Name=email,Value=ricky@example.com Name=email_verified,Value=true \\
        --message-action SUPPRESS --temporary-password 'TempPass123!'
    aws cognito-idp admin-set-user-password --user-pool-id <id> --username ricky@example.com \\
        --password 'RealPass123!' --permanent

Usage:
    python upload_e2e.py \\
        --api-url https://abcd1234.execute-api.us-east-1.amazonaws.com \\
        --client-id <cognito_client_id> \\
        --region us-east-1 \\
        --username ricky@example.com \\
        --password 'RealPass123!' \\
        --file sample_sensors.csv
"""
import argparse
import json
import sys
from pathlib import Path

import boto3
import requests


def get_jwt(region: str, client_id: str, username: str, password: str) -> str:
    cognito = boto3.client("cognito-idp", region_name=region)
    resp = cognito.initiate_auth(
        ClientId=client_id,
        AuthFlow="USER_PASSWORD_AUTH",
        AuthParameters={"USERNAME": username, "PASSWORD": password},
    )
    return resp["AuthenticationResult"]["IdToken"]


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--api-url", required=True)
    parser.add_argument("--client-id", required=True)
    parser.add_argument("--region", default="us-east-1")
    parser.add_argument("--username", required=True)
    parser.add_argument("--password", required=True)
    parser.add_argument("--file", required=True)
    args = parser.parse_args()

    path = Path(args.file)
    if not path.is_file():
        sys.exit(f"file not found: {path}")

    print("[1/3] Getting Cognito JWT ...")
    jwt = get_jwt(args.region, args.client_id, args.username, args.password)
    print("      JWT acquired (len=%d)" % len(jwt))

    print("[2/3] Calling /upload/presign ...")
    presign_url = f"{args.api_url.rstrip('/')}/upload/presign"
    r = requests.get(
        presign_url,
        params={"filename": path.name, "contentType": "text/csv"},
        headers={"Authorization": f"Bearer {jwt}"},
        timeout=15,
    )
    r.raise_for_status()
    presign = r.json()
    print("      Pre-signed URL response:")
    print("      " + json.dumps(presign, indent=2).replace("\n", "\n      "))

    print(f"[3/3] PUT {path} -> S3 (key={presign['key']}) ...")
    with open(path, "rb") as f:
        put = requests.put(presign["uploadUrl"], data=f, headers={"Content-Type": "text/csv"})
    print(f"      HTTP {put.status_code}")
    if put.status_code >= 300:
        print(put.text)
        sys.exit(2)

    print("\nUpload complete. S3 ObjectCreated should now trigger the Lambda which starts Step Functions.")


if __name__ == "__main__":
    main()
