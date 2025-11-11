terraform {
  required_version = ">= 1.5"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = "~> 2.31"
    }
  }
}


provider "aws" {
  region = var.region
}


# VPC simples (pvt + pub)
module "vpc" {
  source  = "terraform-aws-modules/vpc/aws"
  version = "~> 5.0"


  name = "demo-vpc"
  cidr = "10.0.0.0/16"


  azs             = slice(data.aws_availability_zones.available.names, 0, 2)
  private_subnets = ["10.0.1.0/24", "10.0.2.0/24"]
  public_subnets  = ["10.0.101.0/24", "10.0.102.0/24"]


  enable_nat_gateway  = true
  single_nat_gateway  = true
  public_subnet_tags  = { "kubernetes.io/role/elb" = 1 }
  private_subnet_tags = { "kubernetes.io/role/internal-elb" = 1 }
}

data "aws_availability_zones" "available" {}


# EKS + Node Group (2 nós)
module "eks" {
  source  = "terraform-aws-modules/eks/aws"
  version = "~> 20.0"


  cluster_name    = var.cluster_name
  cluster_version = var.cluster_version


  vpc_id                                   = module.vpc.vpc_id
  subnet_ids                               = module.vpc.private_subnets
  control_plane_subnet_ids                 = module.vpc.private_subnets
  enable_cluster_creator_admin_permissions = true

 # >>> Ajustes do endpoint
  cluster_endpoint_public_access  = true
  cluster_endpoint_private_access = false
  cluster_endpoint_public_access_cidrs = [var.my_ip_cidr] # ex: "123.123.123.123/32"

  eks_managed_node_groups = {
    ng-default = {
      min_size       = 2
      max_size       = 3
      desired_size   = 2
      instance_types = ["t3.small"]
      capacity_type  = "ON_DEMAND"
      subnet_ids     = module.vpc.private_subnets
    }
  }
}

# Dados do cluster para provider Kubernetes
data "aws_eks_cluster" "this" {
  name = module.eks.cluster_name
  depends_on = [module.eks]
}

data "aws_eks_cluster_auth" "this" {
  name = module.eks.cluster_name
  depends_on = [module.eks]
}

provider "kubernetes" {
  host                   = data.aws_eks_cluster.this.endpoint
  cluster_ca_certificate = base64decode(data.aws_eks_cluster.this.certificate_authority[0].data)
  token                  = data.aws_eks_cluster_auth.this.token
}


# Namespace e site estático (NGINX)
resource "kubernetes_namespace" "web" {
  metadata { name = var.web_namespace }
}


# Simples site estático via ConfigMap
resource "kubernetes_config_map" "site" {
  metadata {
    name      = "web-index"
    namespace = kubernetes_namespace.web.metadata[0].name
  }

  data = {
    "index.html" = <<-EOT
      <!doctype html>
      <html>
        <head><meta charset="utf-8"><title>Olá EKS!</title></head>
        <body style="font-family: Arial; text-align:center; padding:60px;">
          <h1>Site estático no EKS (nós gerenciados)</h1>
          <p>Servido por NGINX.</p>
        </body>
      </html>
    EOT
  }
}

resource "kubernetes_deployment" "nginx" {
  metadata {
    name      = "nginx-web"
    namespace = kubernetes_namespace.web.metadata[0].name
    labels    = { app = "nginx-web" }
  }
  spec {
    replicas = 1
    selector { match_labels = { app = "nginx-web" } }
    template {
      metadata { labels = { app = "nginx-web" } }
      spec {
        container {
          name  = "nginx"
          image = "nginx:1.25-alpine"
          port { container_port = 80 }
          volume_mount {
            name       = "web-root"
            mount_path = "/usr/share/nginx/html/index.html"
            sub_path   = "index.html"
          }
        }
        volume {
          name = "web-root"
          config_map { name = kubernetes_config_map.site.metadata[0].name }
        }
      }
    }
  }
}

resource "kubernetes_service" "lb" {
  metadata {
    name      = "nginx-lb"
    namespace = kubernetes_namespace.web.metadata[0].name
  }
  spec {
    selector = { app = kubernetes_deployment.nginx.metadata[0].labels.app }
    port {
      port        = 80
      target_port = 80
      protocol    = "TCP"
    }
    type = "LoadBalancer"
  }
}
