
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
output "alb_dns_name" {
  description = "The DNS name of the application load balancer"
  value       = aws_lb.app.dns_name
}
