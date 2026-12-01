#!/bin/bash

set -euo pipefail

exec &> >(tee -a /tmp/logfile.log)

export DEBIAN_FRONTEND=noninteractive
export HOME=/root

####
# MUST BE INITALIZED
####

DB_HOST_IP=localhost
SIGNOZ_SERVER_IP=host.docker.internal

### Decalre and initalize variables

AWS_REGION="us-east-1"
POSTGRESDB_SECRETS_NAME="postgres/credentials"
JWT_SECRET_KEY="jwt/secretkey"

DB_PASS_FILE_ON_HOST="$HOME/secrets/postgres_password"
DB_USER_FILE_ON_HOST="$HOME/secrets/postgres_user"
DB_NAME_FILE_ON_HOST="$HOME/secrets/postgres_name"
JWT_KEY_FILE_ON_HOST="$HOME/secrets/jwt_secret"

# Update and upgrade packages
sudo apt-get update
sudo apt-get upgrade -y
sudo apt-get install unzip -y       # required for aws cli
sudo apt-get install jq -y          # required for aws secret manager

##########################################################################################

if ! pg_isready --version &>/dev/null; then
    sudo apt install -y postgresql-client
fi

##########################################################################################

### Install AWS CLI

if ! aws --version &>/dev/null; then
    curl -fsSL https://awscli.amazonaws.com/v2/install.sh | bash
fi
export PATH="/root/.local/bin:/root/.local/share/aws-cli/v2/current/bin:$PATH"

##########################################################################################


if ! docker --version &>/dev/null; then
    # Add Docker's official GPG key:
    sudo apt update
    sudo apt install -y ca-certificates curl
    sudo install -m 0755 -d /etc/apt/keyrings
    sudo curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
    sudo chmod a+r /etc/apt/keyrings/docker.asc

    # Add the repository to Apt sources:
    sudo tee /etc/apt/sources.list.d/docker.sources <<EOF
Types: deb
URIs: https://download.docker.com/linux/ubuntu
Suites: $(. /etc/os-release && echo "${UBUNTU_CODENAME:-$VERSION_CODENAME}")
Components: stable
Architectures: $(dpkg --print-architecture)
Signed-By: /etc/apt/keyrings/docker.asc
EOF

    sudo apt update
    sudo apt install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin

    sudo groupadd -f docker
    sudo usermod -aG docker $USER

fi

##########################################################################################

if [ ! -d "multi-node-deployment" ]; then
    git clone https://github.com/harshitrajsinha/multi-node-deployment.git
fi

##########################################################################################

# Get Database Credentials

# DB Password
aws secretsmanager get-secret-value \
  --secret-id "$POSTGRESDB_SECRETS_NAME"  \
  --region "$AWS_REGION" \
  --query SecretString \
  --output text | jq -r '.POSTGRES_PASSWORD' \
  > "$DB_PASS_FILE_ON_HOST"

# DB User
aws secretsmanager get-secret-value \
  --secret-id "$POSTGRESDB_SECRETS_NAME"  \
  --region "$AWS_REGION" \
  --query SecretString \
  --output text | jq -r '.POSTGRES_PASSWORD' \
  > "$DB_USER_FILE_ON_HOST"

# DB name
aws secretsmanager get-secret-value \
  --secret-id "$POSTGRESDB_SECRETS_NAME"  \
  --region "$AWS_REGION" \
  --query SecretString \
  --output text | jq -r '.POSTGRES_PASSWORD' \
  > "$DB_NAME_FILE_ON_HOST"

# DB name
aws secretsmanager get-secret-value \
  --secret-id "$JWT_SECRET_KEY"  \
  --region "$AWS_REGION" \
  --query SecretString \
  --output text | jq -r '.SECRET_KEY' \
  > "$JWT_KEY_FILE_ON_HOST"

# Read-only
chmod 600 "$DB_PASS_FILE_ON_HOST"
chmod 600 "$DB_USER_FILE_ON_HOST"
chmod 600 "$DB_NAME_FILE_ON_HOST"
chmod 600 "$JWT_KEY_FILE_ON_HOST"

# Not deleting these file as it may be required during re-run.

cd multi-node-deployment

# Create .env file
cat <<EOF > .env
SECRET_KEY=$(cat "$JWT_KEY_FILE_ON_HOST")
ALGORITHM=HS256
ACCESS_TOKEN_EXPIRE_MINUTES=30

# Application Configuration
APP_NAME=Social Media API
APP_VERSION=1.0.0

DB_NAME=$(cat "$DB_NAME_FILE_ON_HOST")
DB_USER=$(cat "$DB_USER_FILE_ON_HOST")
DB_PASSWORD=$(cat "$DB_PASS_FILE_ON_HOST")
DB_HOST="$DB_HOST_IP"
DB_PORT=5432
EOF

docker build -f docker/Dockerfile -t social-media-app .
docker run --name social-media-app -p 8000:8000 --env-file .env -e OTEL_EXPORTER_OTLP_ENDPOINT=http://"$SIGNOZ_SERVER_IP":4317 social-media-app

