output "argocd_namespace" {
  description = "ArgoCD가 배포된 네임스페이스"
  value       = helm_release.argocd.namespace
}

output "argocd_chart_version" {
  description = "설치된 ArgoCD Helm 차트 버전"
  value       = helm_release.argocd.version
}

output "argocd_local_url" {
  description = "M8 로컬 접속 주소 (Tailscale Serve 백엔드)"
  value       = "http://127.0.0.1:${var.argocd_nodeport}"
}

output "get_initial_admin_password_cmd" {
  description = "초기 admin 비밀번호 조회 명령어"
  value       = "kubectl -n ${var.argocd_namespace} get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d && echo"
}
