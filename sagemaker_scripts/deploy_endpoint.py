#!/usr/bin/env python3
"""
Deploy the trained model from Step Functions as a real-time SageMaker endpoint.

Why a Python script and not Terraform?
    The training job name is dynamic (created by Step Functions per run), and you
    typically want to redeploy the endpoint after each retrain. This script handles:
        1. Find the latest completed training job whose name starts with the prefix
        2. Look up its ModelArtifacts.S3ModelArtifacts
        3. Create (or update) SageMaker Model -> EndpointConfig -> Endpoint

Usage:
    pip install boto3
    python deploy_endpoint.py \\
        --region us-east-1 \\
        --role-arn arn:aws:iam::123:role/hw4-dev-sagemaker-role \\
        --training-prefix hw4-dev-train- \\
        --endpoint-name hw4-dev-endpoint \\
        --instance-type ml.t2.medium

Then invoke with:
    aws sagemaker-runtime invoke-endpoint \\
        --endpoint-name hw4-dev-endpoint \\
        --content-type application/json \\
        --body '{"instances": [[55.0, 1010.0, 1.2, 220.0, 5.0, 1800.0]]}' \\
        out.json && cat out.json
"""
import argparse
import time

import boto3
from botocore.exceptions import ClientError

# Sagemaker-scikit-learn inference image (same family as training but inference variant)
DEFAULT_INFERENCE_IMAGE = (
    "683313688378.dkr.ecr.us-east-1.amazonaws.com/sagemaker-scikit-learn:1.2-1-cpu-py3"
)


def latest_completed_training_job(sm, prefix: str) -> dict:
    """Return the most recent Completed training job whose name starts with prefix."""
    paginator = sm.get_paginator("list_training_jobs")
    candidates = []
    for page in paginator.paginate(
        StatusEquals="Completed", SortBy="CreationTime", SortOrder="Descending", MaxResults=50
    ):
        for job in page["TrainingJobSummaries"]:
            if job["TrainingJobName"].startswith(prefix):
                candidates.append(job)
                break
        if candidates:
            break
    if not candidates:
        raise SystemExit(f"No completed training jobs starting with '{prefix}'")
    desc = sm.describe_training_job(TrainingJobName=candidates[0]["TrainingJobName"])
    return desc


def upsert_model(sm, model_name: str, role_arn: str, image: str, model_data: str, sourcedir: str | None):
    container = {
        "Image": image,
        "ModelDataUrl": model_data,
        "Environment": {
            "SAGEMAKER_PROGRAM": "train.py",
            "SAGEMAKER_REGION": sm.meta.region_name,
        },
    }
    if sourcedir:
        container["Environment"]["SAGEMAKER_SUBMIT_DIRECTORY"] = sourcedir
    try:
        sm.delete_model(ModelName=model_name)
        print(f"Deleted existing model {model_name}")
    except ClientError as e:
        if "Could not find model" not in str(e):
            raise

    sm.create_model(ModelName=model_name, ExecutionRoleArn=role_arn, PrimaryContainer=container)
    print(f"Created model {model_name}")


def upsert_endpoint_config(sm, config_name: str, model_name: str, instance_type: str):
    try:
        sm.delete_endpoint_config(EndpointConfigName=config_name)
        print(f"Deleted existing endpoint config {config_name}")
    except ClientError as e:
        if "Could not find endpoint configuration" not in str(e):
            raise

    sm.create_endpoint_config(
        EndpointConfigName=config_name,
        ProductionVariants=[
            {
                "VariantName": "AllTraffic",
                "ModelName": model_name,
                "InitialInstanceCount": 1,
                "InstanceType": instance_type,
                "InitialVariantWeight": 1.0,
            }
        ],
    )
    print(f"Created endpoint config {config_name}")


def upsert_endpoint(sm, endpoint_name: str, config_name: str):
    try:
        sm.describe_endpoint(EndpointName=endpoint_name)
        sm.update_endpoint(EndpointName=endpoint_name, EndpointConfigName=config_name)
        print(f"Updating existing endpoint {endpoint_name} ...")
    except ClientError as e:
        if "Could not find endpoint" not in str(e):
            raise
        sm.create_endpoint(EndpointName=endpoint_name, EndpointConfigName=config_name)
        print(f"Creating endpoint {endpoint_name} ...")

    waiter = sm.get_waiter("endpoint_in_service")
    waiter.wait(EndpointName=endpoint_name, WaiterConfig={"Delay": 30, "MaxAttempts": 60})
    print(f"Endpoint {endpoint_name} is InService")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--region", default="us-east-1")
    parser.add_argument("--role-arn", required=True, help="SageMaker execution role ARN")
    parser.add_argument("--training-prefix", default="hw4-dev-train-")
    parser.add_argument("--endpoint-name", default="hw4-dev-endpoint")
    parser.add_argument("--instance-type", default="ml.t2.medium")
    parser.add_argument("--image", default=DEFAULT_INFERENCE_IMAGE)
    args = parser.parse_args()

    sm = boto3.client("sagemaker", region_name=args.region)

    print(f"Looking for latest training job starting with '{args.training_prefix}' ...")
    desc = latest_completed_training_job(sm, args.training_prefix)
    job_name = desc["TrainingJobName"]
    model_data = desc["ModelArtifacts"]["S3ModelArtifacts"]
    sourcedir = desc.get("HyperParameters", {}).get("sagemaker_submit_directory")
    print(f"Using training job {job_name}\n  model artifact: {model_data}\n  sourcedir: {sourcedir}")

    stamp = time.strftime("%Y%m%d-%H%M%S")
    model_name = f"{args.endpoint_name}-model-{stamp}"
    config_name = f"{args.endpoint_name}-config-{stamp}"

    upsert_model(sm, model_name, args.role_arn, args.image, model_data, sourcedir)
    upsert_endpoint_config(sm, config_name, model_name, args.instance_type)
    upsert_endpoint(sm, args.endpoint_name, config_name)

    print("\nDone.")
    print(f"Invoke example:")
    print(f"  aws sagemaker-runtime invoke-endpoint \\")
    print(f"      --endpoint-name {args.endpoint_name} \\")
    print(f"      --content-type application/json \\")
    print(f"      --body '{{\"instances\": [[55.0, 1010.0, 1.2, 220.0, 5.0, 1800.0]]}}' \\")
    print(f"      --region {args.region} out.json && cat out.json")


if __name__ == "__main__":
    main()
