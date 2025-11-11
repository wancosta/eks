output "cluster_name" { value = module.eks.cluster_name }
output "cluster_endpoint" { value = module.eks.cluster_endpoint }
output "cluster_security_group_id" { value = module.eks.cluster_security_group_id }
output "node_group_role_name" { value = module.eks.eks_managed_node_groups["ng-default"].iam_role_name }


# IP público do LB do serviço (após criação)
output "nginx_lb_hostname" {
  value       = kubernetes_service.lb.status[0].load_balancer[0].ingress[0].hostname
  description = "Hostname do LoadBalancer do NGINX"
}
