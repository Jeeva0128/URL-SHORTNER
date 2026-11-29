variable "aws_region" {
  type    = string
  default = "ap-south-1"
}

variable "aws_profile" {
  type    = string
  default = "terraform"
}

variable "project_name" {
  type    = string
  default = "url-shortener"
}

variable "domain_name" {
  type    = string
  default = "short.jeevanandan.me"
}
