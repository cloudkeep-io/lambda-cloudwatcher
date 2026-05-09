variable "github_url" {
  description = "The URL of the GitHub release containing the deployment package."
  type        = string
}

variable "metadata_url" {
  description = "The URL of the GitHub release containing the Lambda metadata in JSON format."
  type        = string
}

variable "role_arn" {
  description = "ARN of the IAM role attached to the Lambda Function."
  type        = string
}

