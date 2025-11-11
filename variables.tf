variable "region" {
  type        = string
  description = "AWS Region"
  default     = "us-east-1"
}


variable "cluster_name" {
  type        = string
  description = "Nome do cluster EKS"
  default     = "demo-eks"
}


variable "cluster_version" {
  type        = string
  description = "Versão do EKS"
  default     = "1.33"
}


variable "web_namespace" {
  type        = string
  description = "Namespace do site"
  default     = "web"
}

variable "my_ip_cidr" {
  type        = string
  description = "Liberando acesso com IP Publico"
  default     = "187.75.75.60/32"
}
