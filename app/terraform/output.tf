output "api_endpoint" {
  value = aws_apigatewayv2_api.http.api_endpoint
}

output "shortener_base_url" {
  value = "https://${var.domain_name}"
}