#!/usr/bin/env bash
# Creates the DevOps EC2 (Jenkins, Prometheus, Grafana) using only AWS CLI.
# Safe to re-run: every step first checks if the resource already exists.
set -euo pipefail

# ---- settings ----
REGION="ap-south-1"
PROJECT="expense-tracker"
OWNER="talha"
KEY_NAME="${PROJECT}-devops-key"
SG_NAME="${PROJECT}-devops-sg"
ROLE_NAME="${PROJECT}-devops-role"
PROFILE_NAME="${PROJECT}-devops-profile"
INSTANCE_NAME="${PROJECT}-devops"
INSTANCE_TYPE="t3.medium"
MY_IP="$(curl -s https://checkip.amazonaws.com)/32"
VPC_ID=$(aws ec2 describe-vpcs --region $REGION --filters Name=isDefault,Values=true \
  --query "Vpcs[0].VpcId" --output text)
AMI_ID=$(aws ssm get-parameter --region $REGION \
  --name /aws/service/canonical/ubuntu/server/24.04/stable/current/amd64/hvm/ebs-gp3/ami-id \
  --query Parameter.Value --output text)
TAGS="{Key=Project,Value=$PROJECT},{Key=Env,Value=devops},{Key=Owner,Value=$OWNER}"
echo "IP=$MY_IP VPC=$VPC_ID AMI=$AMI_ID"

# ---- 1. key pair (private key only on laptop, never in Git) ----
if aws ec2 describe-key-pairs --region $REGION --key-names $KEY_NAME >/dev/null 2>&1; then
  echo "Key pair $KEY_NAME already exists, skipping"
else
  aws ec2 create-key-pair --region $REGION --key-name $KEY_NAME --key-type ed25519 \
    --tag-specifications "ResourceType=key-pair,Tags=[$TAGS]" \
    --query KeyMaterial --output text > ~/.ssh/${KEY_NAME}.pem
  chmod 400 ~/.ssh/${KEY_NAME}.pem
fi

# ---- 2. security group + ingress only from my IP ----
SG_ID=$(aws ec2 describe-security-groups --region $REGION \
  --filters Name=group-name,Values=$SG_NAME Name=vpc-id,Values=$VPC_ID \
  --query "SecurityGroups[0].GroupId" --output text)
if [ "$SG_ID" = "None" ]; then
  SG_ID=$(aws ec2 create-security-group --region $REGION --group-name $SG_NAME \
    --description "DevOps EC2: SSH, Jenkins, Grafana, Prometheus from my IP" \
    --vpc-id $VPC_ID --tag-specifications "ResourceType=security-group,Tags=[$TAGS]" \
    --query GroupId --output text)
  for PORT in 22 8080 3000 9090; do
    aws ec2 authorize-security-group-ingress --region $REGION \
      --group-id $SG_ID --protocol tcp --port $PORT --cidr $MY_IP
  done
else
  echo "Security group $SG_NAME already exists ($SG_ID), skipping"
fi
echo "SG=$SG_ID"

# ---- 3. IAM role + instance profile (Jenkins runs Terraform without access keys) ----
if aws iam get-role --role-name $ROLE_NAME >/dev/null 2>&1; then
  echo "Role $ROLE_NAME already exists, skipping"
else
  aws iam create-role --role-name $ROLE_NAME \
    --assume-role-policy-document '{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Principal":{"Service":"ec2.amazonaws.com"},"Action":"sts:AssumeRole"}]}' \
    --tags Key=Project,Value=$PROJECT Key=Env,Value=devops Key=Owner,Value=$OWNER >/dev/null
  # DEV hackathon: Terraform needs to create VPC, EC2, RDS, SG, S3 -> broad access
  aws iam attach-role-policy --role-name $ROLE_NAME \
    --policy-arn arn:aws:iam::aws:policy/AdministratorAccess
fi
if ! aws iam get-instance-profile --instance-profile-name $PROFILE_NAME >/dev/null 2>&1; then
  aws iam create-instance-profile --instance-profile-name $PROFILE_NAME >/dev/null
  aws iam add-role-to-instance-profile --instance-profile-name $PROFILE_NAME --role-name $ROLE_NAME
  echo "Waiting for instance profile to be ready..."
  sleep 15
fi

# ---- 4. EC2 instance ----
INSTANCE_ID=$(aws ec2 describe-instances --region $REGION \
  --filters Name=tag:Name,Values=$INSTANCE_NAME Name=instance-state-name,Values=pending,running,stopped \
  --query "Reservations[0].Instances[0].InstanceId" --output text)
if [ "$INSTANCE_ID" = "None" ]; then
  INSTANCE_ID=$(aws ec2 run-instances --region $REGION \
    --image-id $AMI_ID --instance-type $INSTANCE_TYPE \
    --key-name $KEY_NAME --security-group-ids $SG_ID \
    --iam-instance-profile Name=$PROFILE_NAME \
    --block-device-mappings '[{"DeviceName":"/dev/sda1","Ebs":{"VolumeSize":20,"VolumeType":"gp3","DeleteOnTermination":true}}]' \
    --tag-specifications "ResourceType=instance,Tags=[{Key=Name,Value=$INSTANCE_NAME},$TAGS]" \
                         "ResourceType=volume,Tags=[$TAGS]" \
    --query "Instances[0].InstanceId" --output text)
  echo "Waiting for instance to be running..."
  aws ec2 wait instance-running --region $REGION --instance-ids $INSTANCE_ID
else
  echo "Instance $INSTANCE_NAME already exists ($INSTANCE_ID), skipping"
fi

PUBLIC_IP=$(aws ec2 describe-instances --region $REGION --instance-ids $INSTANCE_ID \
  --query "Reservations[0].Instances[0].PublicIpAddress" --output text)

echo "-----------------------------------------"
echo "Instance ID : $INSTANCE_ID"
echo "Public IP   : $PUBLIC_IP"
echo "SSH         : ssh -i ~/.ssh/${KEY_NAME}.pem ubuntu@$PUBLIC_IP"
echo "-----------------------------------------"
