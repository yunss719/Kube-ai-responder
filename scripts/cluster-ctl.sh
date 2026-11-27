#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# M8 클러스터 편의 제어 스크립트 (듀얼부팅 / Ubuntu Desktop 전환용)
# - stop 시 k3s-killall.sh를 사용해 컨테이너 메모리까지 확실하게 해제
# - start 시 systemd로 k3s 및 기존 배포된 ArgoCD/앱 자동 복구
# ==============================================================================

CMD="${1:-status}"

case "$CMD" in
  start)
    echo "[M8-CTL] k3s 클러스터를 시작합니다..."
    sudo systemctl start k3s
    for i in $(seq 1 30); do
      if kubectl get nodes 2>/dev/null | grep -q " Ready "; then
        break
      fi
      sleep 2
    done
    kubectl get nodes
    echo "[M8-CTL] 클러스터 기동 완료 (Pod들이 순차적으로 올라옵니다)."
    ;;

  stop)
    echo "[M8-CTL] k3s 및 실행 중인 컨테이너를 중지하고 메모리를 해제합니다..."
    if [[ -x /usr/local/bin/k3s-killall.sh ]]; then
      sudo /usr/local/bin/k3s-killall.sh
    else
      sudo systemctl stop k3s
    fi
    echo "[M8-CTL] 중지 완료. 현재 메모리 상태:"
    free -h
    ;;

  enable-autostart)
    echo "[M8-CTL] Ubuntu 부팅 시 k3s 자동 시작을 활성화합니다."
    sudo systemctl enable k3s
    ;;

  disable-autostart)
    echo "[M8-CTL] Ubuntu 부팅 시 k3s 자동 시작을 비활성화합니다 (수동 'make start'로 기동)."
    sudo systemctl disable k3s
    ;;

  status)
    echo "=== k3s Service ==="
    systemctl is-active k3s || true
    echo -n "Autostart: "
    systemctl is-enabled k3s || true
    echo ""
    echo "=== Memory (M8 ~14GB usable) ==="
    free -h
    echo ""
    if systemctl is-active --quiet k3s; then
      echo "=== Kubernetes Nodes ==="
      kubectl get nodes -o wide || true
      echo ""
      echo "=== Pods Summary ==="
      kubectl get pods -A || true
    fi
    ;;

  expose-argocd)
    echo "[M8-CTL] Tailscale Serve로 ArgoCD(127.0.0.1:30080)를 HTTPS(443) 노출합니다..."
    sudo tailscale serve --bg --https=443 http://127.0.0.1:30080
    echo ""
    sudo tailscale serve status
    ;;

  unexpose-argocd)
    echo "[M8-CTL] Tailscale Serve HTTPS(443) 설정을 해제합니다..."
    sudo tailscale serve --https=443 off
    sudo tailscale serve status
    ;;

  *)
    echo "사용법: $0 {start|stop|status|enable-autostart|disable-autostart|expose-argocd|unexpose-argocd}"
    exit 1
    ;;
esac
