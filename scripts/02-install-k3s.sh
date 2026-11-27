#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# M8 단일 노드 k3s 설치 스크립트 (Phase 1)
# - GMKtec M8 (Ubuntu Desktop, 가용 RAM ~14GB) 환경에 맞춘 단일 노드 설치
# - ~/.kube/config 권한(600) 안전 설정으로 kubectl / helm / terraform 바로 연동
# ==============================================================================

log() { echo -e "\n\033[1;34m[K3S-INSTALL]\033[0m $*"; }

if [[ $EUID -eq 0 ]]; then
  echo "이 스크립트는 root가 아닌 일반 사용자(sudo 권한 보유)로 실행해 주세요."
  exit 1
fi

log "1. k3s 단일 노드 설치"
if command -v k3s >/dev/null 2>&1; then
  echo "k3s가 이미 설치되어 있습니다: $(k3s --version | head -n 1)"
else
  # Tailscale IP가 있다면 TLS SAN에 추가해 외부에서도 kubectl 원격 제어 가능하도록 설정
  EXTRA_SAN=""
  if command -v tailscale >/dev/null 2>&1; then
    TS_IP=$(tailscale ip -4 2>/dev/null || true)
    if [[ -n "$TS_IP" ]]; then
      EXTRA_SAN="--tls-san ${TS_IP}"
      echo "Tailscale IP(${TS_IP})를 k3s API TLS SAN에 포함합니다."
    fi
  fi

  curl -sfL https://get.k3s.io | sh -s - server ${EXTRA_SAN}
fi

log "2. 사용자 kubeconfig 설정 (~/.kube/config, mode 600)"
mkdir -p "${HOME}/.kube"
sudo cp /etc/rancher/k3s/k3s.yaml "${HOME}/.kube/config"
sudo chown "$(id -u):$(id -g)" "${HOME}/.kube/config"
chmod 600 "${HOME}/.kube/config"

# .bashrc에 KUBECONFIG 환경변수 등록 (중복 방지)
if ! grep -q 'export KUBECONFIG="${HOME}/.kube/config"' "${HOME}/.bashrc" 2>/dev/null; then
  echo 'export KUBECONFIG="${HOME}/.kube/config"' >> "${HOME}/.bashrc"
fi
export KUBECONFIG="${HOME}/.kube/config"

log "3. 노드 Ready 대기 중..."
for i in $(seq 1 30); do
  if kubectl get nodes 2>/dev/null | grep -q " Ready "; then
    break
  fi
  sleep 2
done

kubectl get nodes -o wide
kubectl get pods -A

log "k3s 설치 완료! 이제 'make tf-init && make tf-apply'로 ArgoCD를 부트스트랩하세요."
