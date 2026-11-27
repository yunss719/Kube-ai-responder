.PHONY: help setup-host install-k3s start stop status enable-autostart disable-autostart \
        tf-init tf-plan tf-apply tf-destroy argocd-pw expose-argocd unexpose-argocd \
        set-repo gitops-bootstrap

TF_DIR := terraform

help: ## 사용 가능한 명령어 목록 출력
	@grep -E '^[a-zA-Z0-9_-]+:.*?## .*$$' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-20s\033[0m %s\n", $$1, $$2}'

# --- Phase 1: M8 호스트 & k3s 설치 ---
setup-host: ## [1단계] Ubuntu 기본 보안(UFW/SSH), Tailscale, Terraform, Helm 설치
	@./scripts/01-setup-host.sh

install-k3s: ## [2단계] 단일 노드 k3s 설치 및 ~/.kube/config 설정
	@./scripts/02-install-k3s.sh

# --- 듀얼부팅 / 데스크톱 편의 제어 ---
start: ## k3s 클러스터 기동 (ArgoCD 및 배포 앱 자동 복구)
	@./scripts/cluster-ctl.sh start

stop: ## k3s 및 모든 컨테이너 중지 (Ubuntu Desktop 메모리 확보)
	@./scripts/cluster-ctl.sh stop

status: ## k3s 서비스, 가용 RAM, 노드 및 Pod 상태 확인
	@./scripts/cluster-ctl.sh status

enable-autostart: ## Ubuntu 부팅 시 k3s 자동 시작 활성화
	@./scripts/cluster-ctl.sh enable-autostart

disable-autostart: ## Ubuntu 부팅 시 k3s 자동 시작 비활성화
	@./scripts/cluster-ctl.sh disable-autostart

# --- Terraform (ArgoCD 부트스트랩) ---
tf-init: ## [3단계] Terraform 초기화 (Helm / Kubernetes Provider 다운로드)
	@terraform -chdir=$(TF_DIR) init

tf-plan: ## Terraform 변경 사항 미리보기
	@terraform -chdir=$(TF_DIR) plan

tf-apply: ## [4단계] Terraform으로 ArgoCD 설치/업데이트
	@terraform -chdir=$(TF_DIR) apply

tf-destroy: ## Terraform으로 설치한 ArgoCD 제거
	@terraform -chdir=$(TF_DIR) destroy

argocd-pw: ## ArgoCD 초기 admin 비밀번호 출력
	@kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d && echo

# --- Tailscale HTTPS 노출 ---
expose-argocd: ## [5단계] Tailscale Serve로 ArgoCD HTTPS(443) 노출
	@./scripts/cluster-ctl.sh expose-argocd

unexpose-argocd: ## Tailscale Serve ArgoCD 노출 해제
	@./scripts/cluster-ctl.sh unexpose-argocd

# --- GitOps 연동 ---
set-repo: ## GitOps 매니페스트의 GitHub 레포 URL 일괄 변경 (예: make set-repo REPO_URL=https://github.com/id/repo.git)
	@if [ -z "$(REPO_URL)" ]; then \
		echo "사용법: make set-repo REPO_URL=https://github.com/<아이디>/<레포명>.git"; \
		exit 1; \
	fi
	@sed -i "s|https://github.com/YOUR_GITHUB_ID/m8-aiops-platform.git|$(REPO_URL)|g" \
		gitops/bootstrap/root-app.yaml gitops/apps/sample-nginx.yaml
	@echo "GitOps repoURL이 $(REPO_URL)로 업데이트되었습니다."

gitops-bootstrap: ## [6단계] ArgoCD App-of-Apps(root-app) 적용
	@if grep -q "YOUR_GITHUB_ID" gitops/bootstrap/root-app.yaml; then \
		echo "[경고] 먼저 GitHub 레포를 생성하고 'make set-repo REPO_URL=...'로 주소를 설정한 뒤 Git Push 하세요."; \
		exit 1; \
	fi
	@kubectl apply -f gitops/bootstrap/root-app.yaml
