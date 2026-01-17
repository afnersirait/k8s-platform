terraform {
  required_version = ">= 1.6"

  backend "s3" {
    bucket         = "k8s-platform-terraform-state"
    key            = "dev/terraform.tfstate"
    region         = "us-west-2"
    encrypt        = true
    dynamodb_table = "k8s-platform-terraform-locks"
  }

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Environment = "dev"
      Project     = "k8s-platform"
      ManagedBy   = "terraform"
    }
  }
}

module "eks" {
  source = "../../modules/eks"

  cluster_name       = "k8s-platform-dev"
  kubernetes_version = "1.28"
  environment        = "dev"

  vpc_cidr             = "10.0.0.0/16"
  private_subnet_cidrs = ["10.0.1.0/24", "10.0.2.0/24", "10.0.3.0/24"]
  public_subnet_cidrs  = ["10.0.101.0/24", "10.0.102.0/24", "10.0.103.0/24"]

  cluster_endpoint_public_access = true

  system_node_instance_types = ["t3.large"]
  system_node_min_size       = 2
  system_node_max_size       = 5
  system_node_desired_size   = 2

  app_node_instance_types = ["t3.xlarge"]
  app_node_min_size       = 2
  app_node_max_size       = 10
  app_node_desired_size   = 2

  tags = {
    Environment = "dev"
    Project     = "k8s-platform"
  }
}
