# --- DynamoDB Storage ---
resource "aws_dynamodb_table" "urls" {
  name         = "${var.project_name}-urls"
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "code"

  attribute {
    name = "code"
    type = "S"
  }
}

# --- Package Python 3.13 Handlers ---
data "archive_file" "create_url_zip" {
  type        = "zip"
  source_file = "${path.module}/../lambda/create_url.py"
  output_path = "${path.module}/.build/create_url.zip"
}

data "archive_file" "redirect_url_zip" {
  type        = "zip"
  source_file = "${path.module}/../lambda/redirect_url.py"
  output_path = "${path.module}/.build/redirect_url.zip"
}

# --- IAM Roles & Least-Privilege Policies ---
data "aws_iam_policy_document" "lambda_assume" {
  statement {
    effect = "Allow"
    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }
    actions = ["sts:AssumeRole"]
  }
}

resource "aws_iam_role" "create_url" {
  name               = "${var.project_name}-create-url-role"
  assume_role_policy = data.aws_iam_policy_document.lambda_assume.json
}

resource "aws_iam_role_policy_attachment" "create_url_logs" {
  role       = aws_iam_role.create_url.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

resource "aws_iam_role_policy" "create_url_ddb" {
  name = "${var.project_name}-create-url-ddb"
  role = aws_iam_role.create_url.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["dynamodb:PutItem"]
      Resource = aws_dynamodb_table.urls.arn
    }]
  })
}

resource "aws_iam_role" "redirect_url" {
  name               = "${var.project_name}-redirect-url-role"
  assume_role_policy = data.aws_iam_policy_document.lambda_assume.json
}

resource "aws_iam_role_policy_attachment" "redirect_url_logs" {
  role       = aws_iam_role.redirect_url.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

resource "aws_iam_role_policy" "redirect_url_ddb" {
  name = "${var.project_name}-redirect-url-ddb"
  role = aws_iam_role.redirect_url.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["dynamodb:GetItem"]
      Resource = aws_dynamodb_table.urls.arn
    }]
  })
}

# --- Lambda Functions (Python 3.13) ---
resource "aws_lambda_function" "create_url" {
  function_name    = "${var.project_name}-create"
  role             = aws_iam_role.create_url.arn
  handler          = "create_url.handler"
  runtime          = "python3.13"
  filename         = data.archive_file.create_url_zip.output_path
  source_code_hash = data.archive_file.create_url_zip.output_base64sha256

  environment {
    variables = {
      TABLE_NAME  = aws_dynamodb_table.urls.name
      BASE_DOMAIN = var.domain_name
    }
  }
}

resource "aws_lambda_function" "redirect_url" {
  function_name    = "${var.project_name}-redirect"
  role             = aws_iam_role.redirect_url.arn
  handler          = "redirect_url.handler"
  runtime          = "python3.13"
  filename         = data.archive_file.redirect_url_zip.output_path
  source_code_hash = data.archive_file.redirect_url_zip.output_base64sha256

  environment {
    variables = {
      TABLE_NAME = aws_dynamodb_table.urls.name
    }
  }
}

# --- HTTP API Gateway v2 & Custom Domain Mapping ---
resource "aws_apigatewayv2_api" "http" {
  name          = "${var.project_name}-api"
  protocol_type = "HTTP"

  cors_configuration {
    allow_origins = [
      "https://url-shortner-ui-8m49-woad.vercel.app",
      "https://jeevanandan.me",
      "*"
    ]
    allow_methods = ["GET", "POST", "OPTIONS"]
    allow_headers = ["content-type"]
    max_age       = 300
  }
}

resource "aws_apigatewayv2_stage" "default" {
  api_id      = aws_apigatewayv2_api.http.id
  name        = "$default"
  auto_deploy = true
}

resource "aws_apigatewayv2_integration" "create_url" {
  api_id                 = aws_apigatewayv2_api.http.id
  integration_type       = "AWS_PROXY"
  integration_uri        = aws_lambda_function.create_url.invoke_arn
  payload_format_version = "2.0"
}

resource "aws_apigatewayv2_integration" "redirect_url" {
  api_id                 = aws_apigatewayv2_api.http.id
  integration_type       = "AWS_PROXY"
  integration_uri        = aws_lambda_function.redirect_url.invoke_arn
  payload_format_version = "2.0"
}

resource "aws_apigatewayv2_route" "post_shorten" {
  api_id    = aws_apigatewayv2_api.http.id
  route_key = "POST /shorten"
  target    = "integrations/${aws_apigatewayv2_integration.create_url.id}"
}

resource "aws_apigatewayv2_route" "get_code" {
  api_id    = aws_apigatewayv2_api.http.id
  route_key = "GET /{code}"
  target    = "integrations/${aws_apigatewayv2_integration.redirect_url.id}"
}

resource "aws_lambda_permission" "allow_apigw_create" {
  statement_id  = "AllowExecutionFromAPIGatewayCreate"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.create_url.function_name
  principal     = "apigateway.amazonaws.com"
  source_arn    = "${aws_apigatewayv2_api.http.execution_arn}/*/*"
}

resource "aws_lambda_permission" "allow_apigw_redirect" {
  statement_id  = "AllowExecutionFromAPIGatewayRedirect"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.redirect_url.function_name
  principal     = "apigateway.amazonaws.com"
  source_arn    = "${aws_apigatewayv2_api.http.execution_arn}/*/*"
}

resource "aws_apigatewayv2_api_mapping" "shortener" {
  api_id      = aws_apigatewayv2_api.http.id
  domain_name = var.domain_name
  stage       = aws_apigatewayv2_stage.default.id
}