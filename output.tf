output "state_bucket_name" {
  description = "S3 bucket storing Terraform remote state"
  value       = aws_s3_bucket.tfstate.id
}

output "acm_validation_records" {
  description = "Add this CNAME record in Namecheap to validate the ACM certificate"
  value = [
    for dvo in aws_acm_certificate.shortener.domain_validation_options : {
      name  = dvo.resource_record_name
      type  = dvo.resource_record_type
      value = dvo.resource_record_value
    }
  ]
}

output "custom_domain_name" {
  description = "Custom domain registered in API Gateway"
  value       = aws_apigatewayv2_domain_name.shortener.domain_name
}

output "custom_domain_target" {
  description = "Add a CNAME record for 'short' pointing to this target in Namecheap"
  value       = aws_apigatewayv2_domain_name.shortener.domain_name_configuration[0].target_domain_name
}