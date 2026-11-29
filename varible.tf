variable "aws_region" {
  description = "AWS region for foundation resources (must match app region)"
  type        = string
  default     = "ap-south-1"
}

variable "aws_profile" {
  description = "Local AWS CLI profile name (set to null in CI/CD)"
  type        = string
  default     = null
}

variable "project_name" {
  description = "Project prefix used for naming and tagging"
  type        = string
  default     = "url-shortener"
}

variable "subdomain_name" {
  description = "Custom subdomain for the URL shortener API and redirects"
  type        = string
  default     = "short.jeevanandan.me"
}