variable "kubeconfig_path" {
  description = "k3s kubeconfig 파일 경로"
  type        = string
  default     = "~/.kube/config"
}

variable "argocd_namespace" {
  description = "ArgoCD를 배포할 Kubernetes 네임스페이스"
  type        = string
  default     = "argocd"
}

variable "argocd_chart_version" {
  description = "argoproj/argo-cd Helm 차트 버전"
  type        = string
  default     = "10.18.3"
}

variable "argocd_nodeport" {
  description = "Tailscale Serve 백엔드용 ArgoCD HTTP NodePort (30000-32767)"
  type        = number
  default     = 30080

  validation {
    condition     = var.argocd_nodeport >= 30000 && var.argocd_nodeport <= 32767
    error_message = "NodePort는 30000에서 32767 사이의 값이어야 합니다."
  }
}
