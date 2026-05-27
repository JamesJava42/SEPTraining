# Homework 4 — Sensor Data Pipeline on AWS

End-to-end IaC + application code for a sensor-data pipeline:

```
                              Cognito JWT
                                  │
        Client ──► API Gateway (HTTP API) ──► Lambda (ping)
                          │
                          └─► VPC Link ──► internal ALB ──► EC2 (Spring Boot)
                                                                │
                                                                ▼
                                                     S3 presigned PUT URL
                                                                │
                                                                ▼
                                                    raw S3 bucket  ──┐
                                                                     │ ObjectCreated
                                                                     ▼
                                                                  Lambda (trigger)
                                                                     │
                                                                     ▼
                                                     Step Functions state machine
                                                                     │
                  ┌──────────────────────┬────────────────────────────┘
                  ▼                      ▼
            Glue Job 1            Glue Job 2                 SageMaker training
       (clean csv -> csv)   (cleaned csv -> parquet)    (parquet -> sklearn model -> S3)
                                                                     │
                                                                     ▼
                                                       SageMaker model endpoint
```

Maps to homework items 1–8.

---

## Repo layout

```
homework4/
├── terraform/
│   ├── environments/dev/      # root: main.tf, variables.tf, outputs.tf, terraform.tfvars
│   └── modules/               # vpc, s3, cognito, lambda, api_gateway, ec2, alb,
│                              # glue, step_functions, sagemaker
├── lambda_src/                # handler.py - APIGW + S3-trigger lambda
├── spring-boot-upload/        # Spring Boot 3.2 + AWS SDK v2 pre-signed URL service
├── glue_scripts/              # job1_clean_csv.py, job2_csv_to_parquet.py
├── sagemaker_scripts/         # train.py (sklearn), deploy_endpoint.py
├── step_functions/            # state-machine.asl.json (reference)
├── data_gen/                  # synthetic sensor CSV generator + e2e upload tester
└── docs/                      # screenshot/notes folder
```

---

## Prerequisites

- AWS CLI configured (`aws configure`) with admin or equivalent permissions
- Terraform >= 1.5
- Java 17 + Maven (to build the Spring Boot jar)
- Python 3.10+ (for helper scripts)
- Region: `us-east-1` (everything wired for this; change `aws_region` + the training-image ECR account if you move regions)

---

## Deploy order (one-shot)

```bash
# 0. Clone & cd into the repo
cd homework4

# 1. Build the Spring Boot jar
cd spring-boot-upload
mvn -q -DskipTests clean package
# produces target/upload-service.jar
cd ..

# 2. Terraform apply (creates everything except the jar upload + Cognito user)
cd terraform/environments/dev
terraform init
terraform validate
terraform apply -var-file=terraform.tfvars

# 3. Capture outputs
terraform output -json > /tmp/tf.json
ARTIFACTS=$(terraform output -raw artifacts_bucket)
RAW=$(terraform output -raw raw_bucket)
APIURL=$(terraform output -raw api_gateway_invoke_url)
POOLID=$(terraform output -raw cognito_user_pool_id)
CLIENTID=$(terraform output -raw cognito_user_pool_client_id)
INSTANCE=$(terraform output -raw ec2_instance_id)
SMROLE=$(terraform output -raw sagemaker_execution_role_arn)
SM_NAME=$(terraform output -raw state_machine_arn | awk -F: '{print $NF}')

# 4. Upload the Spring Boot jar to the artifacts bucket
aws s3 cp ../../../spring-boot-upload/target/upload-service.jar s3://$ARTIFACTS/upload-service.jar

# 5. Have EC2 pull the jar + start the service
aws ec2 reboot-instances --instance-ids $INSTANCE
# (or: ssm send-command to systemctl restart upload.service)

# 6. Create a Cognito user (one-time)
EMAIL=you@example.com
PASS='HW4Pass123!'
aws cognito-idp admin-create-user --user-pool-id $POOLID --username $EMAIL \
    --user-attributes Name=email,Value=$EMAIL Name=email_verified,Value=true \
    --message-action SUPPRESS --temporary-password 'TempPass123!'
aws cognito-idp admin-set-user-password --user-pool-id $POOLID --username $EMAIL \
    --password "$PASS" --permanent
```

---

## Run the pipeline end-to-end

```bash
# 7. Generate sensor data + push it via the pre-signed URL flow
cd ../../../data_gen
python sensor_data_generator.py --rows 5000 --sensors 50 --out sensors.csv

python upload_e2e.py \
    --api-url "$APIURL" \
    --client-id "$CLIENTID" \
    --region us-east-1 \
    --username "$EMAIL" \
    --password "$PASS" \
    --file sensors.csv

# At this point S3 -> Lambda -> Step Functions fires automatically.
# Watch it:
aws stepfunctions list-executions --state-machine-arn $(terraform -chdir=../terraform/environments/dev output -raw state_machine_arn)

# 8. After training completes, deploy the SageMaker endpoint
cd ../sagemaker_scripts
python deploy_endpoint.py \
    --region us-east-1 \
    --role-arn "$SMROLE" \
    --training-prefix hw4-dev-train- \
    --endpoint-name hw4-dev-endpoint \
    --instance-type ml.t2.medium

# 9. Invoke the endpoint
aws sagemaker-runtime invoke-endpoint \
    --endpoint-name hw4-dev-endpoint \
    --content-type application/json \
    --body '{"instances": [[55.0, 1010.0, 1.2, 220.0, 5.0, 1800.0]]}' \
    --region us-east-1 out.json && cat out.json
```

---

## What each homework item maps to

| Item | Where it lives |
|------|----------------|
| 1. Terraform: APIGW + Lambda, modules, separate folder | `terraform/modules/{api_gateway,lambda}`, root in `terraform/environments/dev` |
| 2. Cognito | `terraform/modules/cognito` + JWT authorizer in `modules/api_gateway/main.tf` |
| 4. APIGW → VPC link → ALB → EC2 + Spring Boot pre-signed URL | `modules/{api_gateway,alb,ec2,vpc}` + `spring-boot-upload/` |
| 4a. VPC | `modules/vpc/main.tf` |
| 4b. Subnets + NACL on subnet | `modules/vpc/main.tf` (`aws_network_acl.private`) |
| 4c. SG on EC2 | `modules/ec2/main.tf` (`aws_security_group.ec2`) + `modules/alb/main.tf` ingress rule |
| 5. Generate CSV + upload via pre-signed URL + S3 trigger | `data_gen/sensor_data_generator.py`, `data_gen/upload_e2e.py`, `modules/lambda/main.tf` (`aws_s3_bucket_notification.raw`) |
| 6. Glue workflow + catalog + 2 jobs | `modules/glue/main.tf`, `glue_scripts/job{1,2}_*.py` |
| 7. Step Functions orchestrating Glue → SageMaker training | `modules/step_functions/main.tf`, `sagemaker_scripts/train.py` |
| 8. SageMaker endpoint | `sagemaker_scripts/deploy_endpoint.py` |

---

## Screenshots checklist for the PDF

Take screenshots of these AWS console pages and combine into a single PDF:

1. **Terraform apply** terminal output showing "Apply complete!"
2. **CloudFormation/Terraform state** — `terraform output` listing
3. **VPC dashboard** showing the VPC, subnets (2 public, 2 private), NAT, IGW
4. **NACL** — Network ACLs page showing the private NACL with its rules
5. **EC2 Instances** — instance running in private subnet with the SG attached
6. **Security Groups** — the EC2 SG with ingress rule from ALB SG
7. **ALB** — internal ALB + target group with the EC2 instance healthy
8. **API Gateway** — HTTP API routes (GET /ping, ANY /upload, ANY /upload/{proxy+}) + VPC link + Cognito authorizer
9. **Cognito** — user pool, app client, hosted UI domain, and the created test user
10. **Lambda** — function page + its S3 notification trigger
11. **S3** — all 5 buckets (raw, cleaned, parquet, models, artifacts)
12. **S3 raw bucket** — the uploaded sensors.csv after running `upload_e2e.py`
13. **Glue Workflow** — the workflow graph showing job1 → job2
14. **Glue Catalog** — the database + tables
15. **Glue Job runs** — both succeeded
16. **S3 cleaned bucket** — cleaned csv file
17. **S3 parquet bucket** — parquet file from job2
18. **Step Functions** — the state machine + a successful execution graph
19. **SageMaker Training Jobs** — the completed job started by Step Functions
20. **S3 models bucket** — the model.tar.gz artifact
21. **SageMaker Endpoints** — the deployed endpoint in service
22. **Endpoint invoke output** — terminal showing the prediction response

---

## Tear-down

```bash
cd terraform/environments/dev

# Delete the endpoint first (Terraform doesn't manage it)
aws sagemaker delete-endpoint --endpoint-name hw4-dev-endpoint || true
aws sagemaker delete-endpoint-config --endpoint-config-name $(aws sagemaker list-endpoint-configs --query 'EndpointConfigs[0].EndpointConfigName' --output text) || true

# Empty S3 buckets (force_destroy=true is set but versioned objects sometimes block)
for b in $(terraform output -json | jq -r '. | to_entries[] | select(.key | endswith("_bucket")) | .value.value'); do
    aws s3 rm s3://$b --recursive
    aws s3api delete-objects --bucket $b --delete "$(aws s3api list-object-versions --bucket $b --output=json --query='{Objects: Versions[].{Key:Key,VersionId:VersionId}}')" 2>/dev/null || true
done

terraform destroy -var-file=terraform.tfvars
```

---

## Known gotchas

- **Spring Boot jar must be in `artifacts` bucket before EC2 boots.** If you `terraform apply` first, the user_data script will log a warning and the service won't start until you upload the jar and either reboot or `ssm send-command` a `systemctl restart upload.service`.
- **`terraform apply` runs `gzip` locally** to build `sourcedir.tar.gz` for SageMaker. Make sure `gzip` is on your PATH (default on macOS/Linux, install gzip on Windows or use WSL).
- **Cognito hosted-UI domain prefixes are globally unique.** A random suffix is appended; if `apply` fails on the domain, just retry.
- **The internal ALB is reachable only via the API Gateway VPC link.** You can't hit it directly from your laptop; that's by design. To debug, use SSM Session Manager into the EC2 instance and `curl localhost:8080/upload/health`.
