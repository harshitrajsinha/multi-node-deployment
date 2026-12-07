#!/bin/bash

set -euo pipefail

exec &> >(tee -a /tmp/logfile.log)

export DEBIAN_FRONTEND=noninteractive
export HOME=/root
umask 077

### Decalre and initalize variables

AWS_REGION="us-east-1"
FOUNDRY_FILE_DEST="/opt/compose"

##########################################################################################

## Update and upgrade packages
sudo apt-get update
sudo apt-get upgrade -y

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
Suites: $(. /etc/os-release && echo "${UBUNTU_CODENAME:-$VERSION_CODENAME}")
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

##########################################################################################

### Installing Foundry

mkdir -p "$FOUNDRY_FILE_DEST"
cd "$FOUNDRY_FILE_DEST"
chmod -R 755 "$FOUNDRY_FILE_DEST/" # required by docker clickhouse-server

curl -fsSL https://signoz.io/foundry.sh | bash
export PATH="/root/.local/bin:$PATH"

if foundryctl version &>/dev/null; then
    cat << EOF > casting.yaml
apiVersion: v1alpha1
kind: Installation
metadata:
  name: signoz
spec:
  deployment:
    flavor: compose
    mode: docker
EOF

foundryctl cast -f casting.yaml

else
    echo "Foundryctl already installed??"
fi