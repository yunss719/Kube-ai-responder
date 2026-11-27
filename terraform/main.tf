# ==============================================================================
# Phase 1: Terraform(Helm Provider) 기반 ArgoCD 초기 부트스트랩
# - 클러스터의 GitOps 엔진(ArgoCD) 설치까지만 Terraform이 담당(IaC)
# - 이후 관측성 스택(Phase 2)과 앱(Phase 3)은 ArgoCD(GitOps)가 선언적으로 관리
# ==============================================================================

resource "kubernetes_namespace_v1" "argocd" {
  metadata {
    name = var.argocd_namespace
    labels = {
      "app.kubernetes.io/managed-by" = "terraform"
      "project"                      = "m8-aiops-platform"
    }
  }
}

resource "helm_release" "argocd" {
  name       = "argocd"
  repository = "https://argoproj.github.io/argo-helm"
  chart      = "argo-cd"
  version    = var.argocd_chart_version
  namespace  = kubernetes_namespace_v1.argocd.metadata[0].name

  # CRD 업그레이드 안정성 확보
  atomic          = true
  cleanup_on_fail = true
  wait            = true
  timeout         = 600

  values = [
    templatefile("${path.module}/values/argocd-values.yaml", {
      argocd_nodeport = var.argocd_nodeport
    })
  ]

  depends_on = [
    kubernetes_namespace_v1.argocd
  ]
}
