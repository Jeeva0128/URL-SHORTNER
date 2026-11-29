terraform {
  required_version = ">= 1.11"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
    archive = {
      source  = "hashicorp/archive"
      version = "~> 2.0"
    }
  }

  backend "s3" {
    bucket       = "jeevanandan-url-shortener-tfstate-ap-south-1-633398616178"
    key          = "app/terraform.tfstate"
    region       = "ap-south-1"
    profile      = "terraform"
    encrypt      = true
    use_lockfile = true
  }
}