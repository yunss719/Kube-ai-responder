# M8 미니 PC 기반 Kubernetes + AIOps 플랫폼 (`m8-aiops-platform`)

GMKtec M8 미니 PC(Ubuntu Desktop 256GB + Windows 11 256GB 듀얼부팅, 가용 RAM ~14GB) 위에서 **단일 노드 `k3s` + `Terraform(Helm)` + `ArgoCD(GitOps)` + `Tailscale` + `Observability` + `Gemini API AIOps`**를 구축하는 프로젝트입니다.

## 디렉토리 구조

```text
m8-aiops-platform/
├── Makefile                    # 원클릭 설치·제어(start/stop/tf-apply/expose-argocd)
├── scripts/
│   ├── 01-setup-host.sh        # Clean Ubuntu 서버화(절전방지/듀얼부팅시간/inotify/UFW) + 도구 일괄 설치
│   ├── 02-install-k3s.sh       # 단일 노드 k3s 설치 + ~/.kube/config 권한 설정
│   └── cluster-ctl.sh          # 듀얼부팅/데스크톱 전환용 k3s start/stop/status
├── terraform/                  # IaC: Terraform Helm Provider로 ArgoCD 부트스트랩
│   ├── versions.tf
│   ├── providers.tf
│   ├── variables.tf
│   ├── main.tf
│   ├── outputs.tf
│   └── values/argocd-values.yaml
├── gitops/                     # GitOps: ArgoCD App-of-Apps 선언적 관리
│   ├── bootstrap/root-app.yaml
│   ├── apps/sample-nginx.yaml
│   └── manifests/sample-nginx/
└── apps/                       # Phase 2~3 애플리케이션 코드 (demo-app, ai-responder)
```

---

## Clean Ubuntu Desktop에서 처음부터 시작하기 (Phase 1)

> **권장 하드웨어 연결:** GMKtec M8은 Dual 2.5GbE 유선 랜 포트가 있으므로, 서버 안정성을 위해 가능하면 **유선 LAN 연결**을 권장합니다.

### 0) 프로젝트 폴더를 M8 Ubuntu로 가져오기
아무것도 설치되지 않은 상태이므로 `make`가 아직 없습니다.
- USB 또는 브라우저/파일 전송으로 `m8-aiops-platform/` 폴더를 M8의 `~/m8-aiops-platform`에 복사한 뒤 터미널에서 이동합니다.
  ```bash
  cd ~/m8-aiops-platform
  chmod +x scripts/*.sh
  ```

### 1) 호스트 초기 세팅 (`make` 없이 `bash`로 직접 실행)
```bash
bash scripts/01-setup-host.sh
```
이 스크립트 한 번으로 Clean Ubuntu에 아래 항목이 모두 자동 설정됩니다:
- 필수 도구: `git`, `curl`, `make`, `jq`, `vim`, `htop`, `python3-venv`, `openssh-server`
- 인프라/개발 도구: `Docker`, `GitHub CLI(gh)`, `Tailscale`, `Terraform`, `Helm`
- **Ubuntu Desktop 서버화:** 자동 절전(`sleep/suspend`) 차단, Win11 듀얼부팅 시간 오차(RTC) 보정, `inotify` 커널 한도 상향, `k3s` 호환 UFW 방화벽 적용

완료 후 Docker 그룹 권한을 현재 쉘에 반영합니다:
```bash
newgrp docker
```

### 2) Tailscale 연결 및 원격 작업 환경 열기
```bash
sudo tailscale up --ssh
```
- 터미널에 나오는 인증 URL을 브라우저로 열어 로그인합니다.
- [Tailscale Admin Console](https://login.tailscale.com/admin/dns) → **DNS** 메뉴에서 아래 2가지를 켭니다:
  1. **MagicDNS** 활성화
  2. **HTTPS Certificates** 활성화 (ArgoCD에 무료 `https://*.ts.net` 인증서 자동 발급용)
- **팁:** 이 단계가 끝나면 이제 평소 쓰시는 노트북/메인 PC에서도 Tailscale만 설치하면 `ssh <m8-유저명>@<m8-호스트명>`으로 M8에 원격 접속해 편하게 작업할 수 있습니다.

### 3) 단일 노드 `k3s` 설치
이제 `make`가 설치되었으므로 Makefile 명령어를 사용할 수 있습니다.
```bash
make install-k3s
source ~/.bashrc
make status
```
- `k3s` 노드 상태가 `Ready`이고, `free -h`로 가용 메모리가 정상 확인되면 성공입니다.

### 4) Terraform(Helm Provider)으로 ArgoCD 부트스트랩
```bash
make tf-init
make tf-plan
make tf-apply
```
- 초기 `admin` 비밀번호 조회:
```bash
make argocd-pw
```

### 5) Tailscale Serve로 ArgoCD HTTPS 접속 구성
```bash
make expose-argocd
```
- 출력되는 `https://<m8-호스트명>.<tailnet>.ts.net` 주소로 접속해 `admin` 계정으로 로그인합니다.

### 6) GitHub 레포 생성 및 GitOps(App-of-Apps) 연동
Clean Ubuntu에 함께 설치된 `gh` CLI를 이용하면 터미널에서 바로 GitHub 로그인과 레포 생성이 가능합니다.
```bash
# Git 사용자 정보 및 GitHub 로그인 (최초 1회)
git config --global user.name "본인이름"
git config --global user.email "본인이메일"
gh auth login

# GitHub 레포 생성 (예: 공개 또는 비공개 선택 가능, 비공개 시 ArgoCD에 토큰/SSH 등록 필요 → 포트폴리오용 Public 권장)
gh repo create m8-aiops-platform --public

# GitOps 매니페스트의 레포 주소를 본인 주소로 자동 치환
make set-repo REPO_URL=https://github.com/<본인아이디>/m8-aiops-platform.git

# 최초 커밋 & Push
git init && git branch -M main
git add . && git commit -m "feat: phase 1 terraform argocd bootstrap and gitops skeleton"
git remote add origin https://github.com/<본인아이디>/m8-aiops-platform.git
git push -u origin main

# ArgoCD Root Application 적용
make gitops-bootstrap
```
- ArgoCD 웹 UI에서 `root-app`과 `sample-nginx`가 **Healthy / Synced**로 자동 배포되면 **Phase 1 완료**입니다.

---

## 듀얼부팅 / 일상 데스크톱 전환 팁

- **우분투 부팅 시 자동 기동:** 기본값으로 켜져 있어 윈도우에서 작업하다 우분투로 재부팅하면 `k3s`와 ArgoCD/모니터링이 자동 복구됩니다.
- **우분투를 일반 데스크톱으로만 쓸 때 (RAM 확보):**
  ```bash
  make stop     # k3s 및 컨테이너를 종료해 메모리 반환
  make start    # 다시 클러스터 기동
  ```
- 부팅 시 자동 시작을 끄고 수동으로만 켜고 싶다면 `make disable-autostart`를 실행하세요.
