#!/bin/bash

set -euo pipefail

exec &> >(tee -a /tmp/logfile.log)

export DEBIAN_FRONTEND=noninteractive
export HOME=/root
umask 077

####
# MUST BE INITALIZED
####

DB_HOST_IP="${db_server_ip}"
SIGNOZ_SERVER_IP="${monitoring_server_ip}"

### Decalre and initalize variables

AWS_REGION="${aws_region}"
POSTGRESDB_SECRETS_NAME="postgres/credentials"
DOCKERHUB_SECRETS_NAME="docker/credentials"
JWT_SECRET_KEY="jwt/secretkey"

GIST_SECRET_NAME="github/gist/credentials"

OTEL_FILE_DEST="/opt/otel"
OTEL_EC2_SERVER_GIST_ID=21f1db344bc6f3cf42716a4d12e80327

DB_PASS_FILE_ON_HOST="$HOME/secrets/postgres_password"
DB_USER_FILE_ON_HOST="$HOME/secrets/postgres_user"
DB_NAME_FILE_ON_HOST="$HOME/secrets/postgres_name"
JWT_KEY_FILE_ON_HOST="$HOME/secrets/jwt_secret"

##########################################################################################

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
    echo "########## Installing AWS CLI ##########"
    curl -fsSL https://awscli.amazonaws.com/v2/install.sh | bash
else
    echo "AWS CLI already installed??"
fi
export PATH="/root/.local/bin:/root/.local/share/aws-cli/v2/current/bin:$PATH"

##########################################################################################

### Install Docker
if ! docker --version &>/dev/null; then
    echo "########## Installing Docker ##########"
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
Suites: $(. /etc/os-release && echo "$${UBUNTU_CODENAME:-$${VERSION_CODENAME:-}}")
Components: stable
Architectures: $(dpkg --print-architecture)
Signed-By: /etc/apt/keyrings/docker.asc
EOF

    sudo apt update
    sudo apt install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin

    sudo groupadd -f docker
    sudo usermod -aG docker $USER

else
    echo "Docker already installed??"
fi

### Authenticate Docker if using DHI

# Retrieve credentials from AWS Secrets Manager
if (docker --version &>/dev/null) && (aws --version &>/dev/null); then
    echo "Retrieve credentials from AWS Secrets Manager..."

    SECRET=$(aws secretsmanager get-secret-value \
        --secret-id "$DOCKERHUB_SECRETS_NAME" \
        --region "$AWS_REGION" \
        --query SecretString \
        --output text)
    DOCKER_USERNAME=$(echo "$SECRET" | jq -er '.username')
    DOCKER_PASSWORD=$(echo "$SECRET" | jq -er '.password')

    # Authenticate with registry (NOT REQUIRED UNLESS DHI IMAGE IS USED)
    echo "$DOCKER_PASSWORD" | docker login dhi.io \
        --username "$DOCKER_USERNAME" \
        --password-stdin
    # Cleanup
    unset SECRET DOCKER_USERNAME DOCKER_PASSWORD
    echo "Successfully authenticated with dhi.io"

    chmod 700 "$HOME/.docker"
    chmod 600 "$HOME/.docker/config.json"
else
    echo "Could not retrieve credentials from AWS Secrets Manager"
fi

##########################################################################################

# Get Database Credentials

mkdir -p "$HOME/secrets"
chmod 700 "$HOME/secrets"


# DB Password
if aws --version &>/dev/null; then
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
    --output text | jq -r '.POSTGRES_USER' \
    > "$DB_USER_FILE_ON_HOST"

  # DB name
  aws secretsmanager get-secret-value \
    --secret-id "$POSTGRESDB_SECRETS_NAME"  \
    --region "$AWS_REGION" \
    --query SecretString \
    --output text | jq -r '.POSTGRES_DB' \
    > "$DB_NAME_FILE_ON_HOST"

  # JWT key
  aws secretsmanager get-secret-value \
    --secret-id "$JWT_SECRET_KEY"  \
    --region "$AWS_REGION" \
    --query SecretString \
    --output text | jq -r '.JWT_AUTH_SECRET_KEY' \
    > "$JWT_KEY_FILE_ON_HOST"

  chmod 600 "$DB_PASS_FILE_ON_HOST"
  chmod 600 "$DB_USER_FILE_ON_HOST"
  chmod 600 "$DB_NAME_FILE_ON_HOST"
  chmod 600 "$JWT_KEY_FILE_ON_HOST"

else
  echo "Could not get credentials from AWS Secrets Manager."
fi

# Not deleting these file as it may be required during re-run.

##########################################################################################

if [ ! -d "multi-node-deployment" ]; then
    cd $HOME
    git clone https://github.com/harshitrajsinha/multi-node-deployment.git
fi

cd $HOME
if [ -d "multi-node-deployment" ]; then
    cd multi-node-deployment
    chmod -R 755 ./app/   # adding read and exeucte permission for "Others" to app/ as it will be copied inside docker container and handled by "postgres" user

    # Create .env file
    cat <<EOF > .env
SECRET_KEY=$$(cat "$JWT_KEY_FILE_ON_HOST")
ALGORITHM=HS256
ACCESS_TOKEN_EXPIRE_MINUTES=30

# Application Configuration
APP_NAME=Social Media API
APP_VERSION=1.0.0

DB_NAME=$(cat "$DB_NAME_FILE_ON_HOST")
DB_USER=$(cat "$DB_USER_FILE_ON_HOST")
DB_PASSWORD=$(cat "$DB_PASS_FILE_ON_HOST")
DB_HOST=$DB_HOST_IP
DB_PORT=5432
SIGNOZ_SERVER_IP=$SIGNOZ_SERVER_IP:4317
EOF


  docker compose up -d

else
    echo "'multi-node-deployment' directory not found."
fi

##########################################################################################

### EC2 server Monitoring via Signoz

# Download OTEL collector agent

wget https://github.com/open-telemetry/opentelemetry-collector-releases/releases/download/v0.165.0/otelcol-contrib_0.165.0_linux_amd64.deb
sudo dpkg -i otelcol-contrib_0.165.0_linux_amd64.deb

rm otelcol-contrib_0.165.0_linux_amd64.deb


### Download Otel config file from Gist

mkdir -p "$OTEL_FILE_DEST"

# Retrieve PAT from AWS Secrets Manager
if (aws --version &>/dev/null) && (git --version &>/dev/null); then
    echo "Retrieve PAT from AWS Secrets Manager..."

    GITHUB_TOKEN=$(aws secretsmanager get-secret-value \
        --secret-id "$GIST_SECRET_NAME" \
        --region "$AWS_REGION" \
        --query SecretString \
        --output text | jq -er '.token')

    # Download OTEL collector config file
    git clone "https://$${GITHUB_TOKEN}@gist.github.com/$${OTEL_EC2_SERVER_GIST_ID}.git" \
        "$OTEL_FILE_DEST"
    chmod go+r "$OTEL_FILE_DEST"/*
    # to allow otelcol-contrib user to read the configuration file.
    # NOTE that we have not given read and execute permissions for others on "OTEL_FILE_DEST" directory but only to the files (specifically config file) within this directory as 
    # the linux root user moves the configuration file from this directory to /etc/otelcol-contrib. Hence, otelcol-contrib user does not need to open "this" directory.


    # Clean up token from shell variable
    unset GITHUB_TOKEN
else
    echo "Could not retrieve PAT from AWS Secrets Manager"
fi

if otelcol-contrib --version &>/dev/null; then
    cd /etc/otelcol-contrib
    mv "$OTEL_FILE_DEST"/ec2-server-monitoring-signoz.yaml ./config.yaml


    # Change ENDPOINT value to Signoz server's private IP
    cat > /etc/otelcol-contrib/secrets.env <<EOF
OTLP_DESTINATION_ENDPOINT="$SIGNOZ_SERVER_IP:4317"
EOF

    chown root:root /etc/otelcol-contrib/secrets.env
    chmod 600 /etc/otelcol-contrib/secrets.env

    # Create systemd override directory
    mkdir -p /etc/systemd/system/otelcol-contrib.service.d
    # Configure systemd to load environment variables
    cat > /etc/systemd/system/otelcol-contrib.service.d/override.conf <<EOF
[Service]
EnvironmentFile=/etc/otelcol-contrib/secrets.env
EOF

    sudo usermod -aG docker otelcol-contrib  # To allow otelcol-contrib user to collect metrics from docker container

    # Reload systemd configuration
    systemctl daemon-reload

    systemctl start otelcol-contrib

    sleep 60
    sudo systemctl restart otelcol-contrib


    echo "Server monitoring setup successfully"

else
    echo "OTEL collector agent not downloaded?"
fi

##########################################################################################