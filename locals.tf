data "aws_caller_identity" "current" {}

locals {
  state_bucket_name = "jeevanandan-${var.project_name}-tfstate-${var.aws_region}-${data.aws_caller_identity.current.account_id}"

  common_tags = {
    Project   = var.project_name
    Layer     = "foundation"
    ManagedBy = "terraform"
  }
}