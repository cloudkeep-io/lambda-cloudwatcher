locals {
  version       = "v0.1.0"
  owner         = "cloudkeep-io"
  repo          = "lambda-cloudwatch-alarm-slack"
  function_name = "lambda_function"
  handler       = "lambda_handler"
  runtime       = "Python3.11"
  base_url      = "https://github.com/${owner}/${repo}/releases/download/${version}"
  zip_name      = "${repo}-${version}.zip"
}

# Fetch Lambda zip's hash
data "http" "lambda_package_hash" {
  url = "${local.base_url}/${local.zip_name}.sha256"
}

# Download Lambda deployment package if source_code_hash changes
resource "null_resource" "download_lambda_package" {
  provisioner "local-exec" {
    command = "curl -L -O ${local.base_url}/${local.zip_name}"
  }

  triggers = {
    source_code_hash = data.http.lambda_package_hash.body
  }
}

# Deploy the Lambda function
resource "aws_lambda_function" "cloudwatch_alarm_slack" {
  function_name    = local.function_name
  handler          = local.handler
  runtime          = local.runtime
  role             = aws_iam_role.iam_for_lambda.arn
  filename         = local.zip_name
  source_code_hash = data.http.lambda_package_hash.body

  depends_on = [null_resource.download_lambda_package]
}

# Clean up the downloaded deployment package after Lambda deployment
resource "null_resource" "cleanup_zip" {
  provisioner "local-exec" {
    command = "rm -f ${local.zip_name}"
  }

  triggers = {
    source_code_hash = data.http.lambda_package_hash.body
  }

  depends_on = [aws_lambda_function.cloudwatch_alarm_slack]
}

resource "aws_iam_role" "iam_for_lambda" {
  name = "iam_for_lambda"
  assume_role_policy = jsonencode({
    Version = "2012-10-17",
    Statement = [
      {
        Action = "sts:AssumeRole",
        Effect = "Allow",
        Principal = {
          Service = "lambda.amazonaws.com"
        }
      }
    ]
  })
}

resource "aws_iam_policy" "lambda_exec_policy" {
  name        = "LambdaExecutionPolicy"
  description = "Policy that allows the Lambda function to interact with necessary AWS services"

  policy = jsonencode({
    Version = "2012-10-17",
    Statement = [
      {
        Action = [
          "logs:CreateLogGroup",
          "logs:CreateLogStream",
          "logs:PutLogEvents"
        ],
        Effect = "Allow",
        Resource = "arn:aws:logs:*:*:*"
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "lambda_exec_role_attach" {
  policy_arn = aws_iam_policy.lambda_exec_policy.arn
  role       = aws_iam_role.iam_for_lambda.name
}


resource "aws_cloudwatch_event_rule" "cloudwatch_alarm_rule" {
  name        = "cloudwatch-alarm-rule"
  description = "Trigger when the CloudWatch Alarm changes state"

  event_pattern = jsonencode({
    source = ["aws.cloudwatch"],
    detail_type = ["CloudWatch Alarm State Change"],
    detail = {
      state = ["ALARM"]
    }
  })
}

resource "aws_cloudwatch_event_target" "event_target" {
  rule      = aws_cloudwatch_event_rule.cloudwatch_alarm_rule.name
  target_id = "SendToLambdaFunction"
  arn       = aws_lambda_function.cloudwatch_alarm_slack.arn
}

resource "aws_lambda_permission" "allow_cloudwatch" {
  statement_id  = "AllowExecutionFromCloudWatch"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.cloudwatch_alarm_slack.function_name
  principal     = "events.amazonaws.com"
  source_arn    = aws_cloudwatch_event_rule.cloudwatch_alarm_rule.arn
}

