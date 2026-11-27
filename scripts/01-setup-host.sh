#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# M8 Ubuntu Desktop (Clean 설치 직후) 초기 세팅 스크립트 (Phase 1)
# - make 없이 바로 실행 가능: bash scripts/01-setup-host.sh
# - 기본 패키지, OpenSSH, Docker, GitHub CLI(gh), Tailscale, Terraform, Helm 설치
# - Ubuntu Desktop 서버화 필수 설정:
#   1) 자동 절전(Suspend/Hibernate) 비활성화
#   2) Windows 11 듀얼부팅 RTC 시간 동기화 (TLS/K8s 토큰 오류 방지)
#   3) inotify 커널 한도 상향 (Prometheus/Loki/Alloy 파일 감시 오류 방지)
#   4) UFW 방화벽 (SSH + Tailscale + k3s Pod/Service CIDR 허용)
# ==============================================================================

log() { echo -e "\n\033[1;34m[M8-SETUP]\033[0m $*"; }

if [[ $EUID -eq 0 ]]; then
  echo "이 스크립트는 root가 아닌 일반 사용자(sudo 권한 보유)로 실행해 주세요."
  exit 1
fi

log "1. 시스템 패키지 업데이트 및 필수 도구 설치"
sudo apt-get update -y
sudo apt-get install -y \
  curl wget git jq make vim htop unzip net-tools \
  ca-certificates gnupg lsb-release apt-transport-https \
  ufw openssh-server python3-pip python3-venv

log "2. Ubuntu Desktop 서버화 설정 (시간대 / 듀얼부팅 RTC / 절전 방지 / inotify)"
# 한국 시간대 + Win11 듀얼부팅 시 9시간 오차(RTC) 방지
sudo timedatectl set-timezone Asia/Seoul
sudo timedatectl set-local-rtc 1 --adjust-system-clock || true
sudo timedatectl set-ntp true || true

# Ubuntu Desktop 기본 자동 절전 차단 (원격 접속/클러스터 끊김 방지)
sudo systemctl mask sleep.target suspend.target hibernate.target hybrid-sleep.target

# 관측성 스택(Loki/Alloy/Prometheus)용 inotify 한도 상향
cat <<'EOF' | sudo tee /etc/sysctl.d/99-k3s-aiops.conf >/dev/null
fs.inotify.max_user_watches = 524288
fs.inotify.max_user_instances = 1024
EOF
sudo sysctl --system >/dev/null

log "3. OpenSSH 서버 활성화"
sudo systemctl enable --now ssh

log "4. Docker 설치 (Phase 2~3 앱 빌드 및 k3d 멀티 노드 실습용)"
if ! command -v docker >/dev/null 2>&1; then
  sudo apt-get install -y docker.io
  sudo systemctl enable --now docker
  sudo usermod -aG docker "$USER"
  echo "Docker 설치 완료 (그룹 권한 반영을 위해 추후 재로그인 또는 'newgrp docker' 필요)"
else
  echo "Docker가 이미 설치되어 있습니다: $(docker --version)"
fi

log "5. GitHub CLI (gh) 설치"
if ! command -v gh >/dev/null 2>&1; then
  sudo install -m 0755 -d /etc/apt/keyrings
  curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg | \
    sudo tee /etc/apt/keyrings/githubcli-archive-keyring.gpg >/dev/null
  sudo chmod go+r /etc/apt/keyrings/githubcli-archive-keyring.gpg
  echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" | \
    sudo tee /etc/apt/sources.list.d/github-cli.list >/dev/null
  sudo apt-get update -y
  sudo apt-get install -y gh
else
  echo "gh가 이미 설치되어 있습니다: $(gh --version | head -n 1)"
fi

log "6. Tailscale 설치"
if ! command -v tailscale >/dev/null 2>&1; then
  curl -fsSL https://tailscale.com/install.sh | sh
else
  echo "Tailscale이 이미 설치되어 있습니다."
fi

log "7. Terraform 설치 (HashiCorp 공식 APT 저장소)"
if ! command -v terraform >/dev/null 2>&1; then
  sudo install -m 0755 -d /etc/apt/keyrings
  curl -fsSL https://apt.releases.hashicorp.com/gpg | \
    sudo gpg --dearmor --yes -o /etc/apt/keyrings/hashicorp-archive-keyring.gpg
  sudo chmod a+r /etc/apt/keyrings/hashicorp-archive-keyring.gpg
  echo "deb [signed-by=/etc/apt/keyrings/hashicorp-archive-keyring.gpg] https://apt.releases.hashicorp.com $(lsb_release -cs) main" | \
    sudo tee /etc/apt/sources.list.d/hashicorp.list >/dev/null
  sudo apt-get update -y
  sudo apt-get install -y terraform
else
  echo "Terraform이 이미 설치되어 있습니다: $(terraform version | head -n 1)"
fi

log "8. Helm 설치"
if ! command -v helm >/dev/null 2>&1; then
  curl -fsSL https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | bash
else
  echo "Helm이 이미 설치되어 있습니다: $(helm version --short)"
fi

log "9. UFW 방화벽 기본 규칙 설정 (SSH + Tailscale + k3s Pod/Service CIDR)"
sudo ufw default deny incoming
sudo ufw default allow outgoing
sudo ufw allow 22/tcp comment 'SSH'
sudo ufw allow in on tailscale0 comment 'Tailscale mesh traffic'
sudo ufw allow from 10.42.0.0/16 to any comment 'k3s pods'
sudo ufw allow from 10.43.0.0/16 to any comment 'k3s services'
sudo ufw --force enable
sudo ufw status verbose

log "Clean Ubuntu 초기 세팅 완료!"
cat <<'EOF'

[다음 단계]
1. (권장) Docker 그룹 권한 즉시 반영:
   newgrp docker

2. Tailscale 로그인 및 연결:
   sudo tailscale up --ssh
   → 브라우저 링크로 로그인 후, Tailscale Admin Console → DNS에서
     'MagicDNS' 와 'HTTPS Certificates' 를 활성화하세요.

3. k3s 설치 실행 (이제 make 사용 가능):
   make install-k3s
   source ~/.bashrc

4. (선택) GitHub 로그인 (터미널에서 레포 생성/Push 간편화):
   gh auth login

5. (보안 권장) SSH 키 접속 확인 후 비밀번호 로그인 비활성화:
   echo 'PasswordAuthentication no' | sudo tee /etc/ssh/sshd_config.d/99-hardening.conf
   sudo systemctl reload ssh
EOF
