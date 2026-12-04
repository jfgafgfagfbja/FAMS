#!/bin/bash
# Cai dat lan dau may chu FAMS (Ubuntu): swap, Docker, Tailscale, ma nguon.
set -e
export DEBIAN_FRONTEND=noninteractive

echo "== 1. Swap 4 GB (may chi co 2 GB RAM; nap mo hinh nhan dien luc khoi dong ton toi 1,3 GB)"
if ! swapon --show | grep -q /swapfile; then
  sudo fallocate -l 4G /swapfile
  sudo chmod 600 /swapfile
  sudo mkswap /swapfile >/dev/null
  sudo swapon /swapfile
  grep -q '^/swapfile' /etc/fstab || echo '/swapfile none swap sw 0 0' | sudo tee -a /etc/fstab >/dev/null
  echo 'vm.swappiness=10' | sudo tee /etc/sysctl.d/90-fams-swap.conf >/dev/null
  sudo sysctl -q -p /etc/sysctl.d/90-fams-swap.conf
fi
free -m | head -3

echo "== 2. Docker (goi cua Ubuntu)"
sudo apt-get update -qq
sudo apt-get install -y -qq docker.io docker-compose-v2 git >/dev/null
sudo systemctl enable --now docker >/dev/null 2>&1
sudo usermod -aG docker ubuntu
docker --version
docker compose version

echo "== 3. Tailscale"
if ! command -v tailscale >/dev/null; then
  curl -fsSL https://tailscale.com/install.sh | sh >/dev/null
fi
sudo systemctl enable --now tailscaled >/dev/null 2>&1
tailscale version | head -1

echo "== 4. Ma nguon"
sudo mkdir -p /opt/fams
sudo chown ubuntu:ubuntu /opt/fams
if [ ! -d /opt/fams/src/.git ]; then
  git clone -q --depth 1 --branch master https://github.com/jfgafgfagfbja/FAMS.git /opt/fams/src
fi
git -C /opt/fams/src log --oneline -1
mkdir -p /opt/fams/web /opt/fams/evidence /opt/fams/models /opt/fams/backup
echo "== XONG"
