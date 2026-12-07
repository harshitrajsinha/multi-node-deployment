variable "aws_region" {
  description = "AWS region to deploy the EC2 instance in"
  type        = string
  default     = "us-east-1"
}

variable "vpc_cidr" {
  description = "VPC CIDR range"
  type        = string
  default     = "12.12.0.0/16"
}

variable "availability_zones" {
  description = "List of configured availability zones"
  type        = list(string)
  default     = ["us-east-1a", "us-east-1b", "us-east-1c", "us-east-1d"]
}

variable "public_subnets" {
  description = "List of configured public subnets"
  type        = list(string)
  default     = ["12.12.1.0/24", "12.12.2.0/24", "12.12.3.0/24", "12.12.4.0/24"]
}

variable "vpc_public_ip" {
  description = "Allow public IP on launch?"
  type        = bool
  default     = true
}

variable "app_server_storage" {
  description = "Volume size of App server"
  type        = number
  default     = 8
}
variable "app_server_type" {
  description = "Instance type of App server"
  type        = string
  default     = "t3a.small"
}

variable "db_server_storage" {
  description = "Volume size of db server"
  type        = number
  default     = 10
}
variable "db_server_type" {
  description = "Instance type of db server"
  type        = string
  default     = "t3a.small"
}

variable "monitoring_server_storage" {
  description = "Volume size of monitoring server"
  type        = number
  default     = 12
}
variable "monitoring_server_type" {
  description = "Instance type of monitoring server"
  type        = string
  default     = "t3a.medium"
}