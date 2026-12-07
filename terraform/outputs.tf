
# Monitoring Server Outputs
output "monitoring_instance_id" {
  description = "The ID of the monitoring instance"
  value       = module.ec2_monitoring.id
}

output "monitoring_public_ip" {
  description = "The public IP address assigned to the monitoring instance"
  value       = module.ec2_monitoring.public_ip
}

# Database Server Outputs
output "db_instance_id" {
  description = "The ID of the database instance"
  value       = module.ec2_db.id
}

output "db_public_ip" {
  description = "The public IP address assigned to the database instance"
  value       = module.ec2_db.public_ip
}

# App Server Outputs
# output "app_instance_id" {
#   description = "The ID of the app instance"
#   value       = module.ec2_app.id
# }

# output "app_public_ip" {
#   description = "The public IP address assigned to the app instance"
#   value       = module.ec2_app.public_ip
# }
