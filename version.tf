terraform {
  required_version = ">= 1.11"
  
backend "s3" {
  bucket       = "jeevanandan-url-shortener-tfstate-ap-south-1-633398616178"
  key          = "foundation/terraform.tfstate"
  region       = "ap-south-1"
  profile      = "terraform"
  encrypt      = true
  use_lockfile = true
}

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}