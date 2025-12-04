# Outputs for EC2 deployment

output "vpc_id" {
  description = "ID of the VPC"
  value       = aws_vpc.sre_vpc.id
}

output "vpc_cidr" {
  description = "CIDR block of the VPC"
  value       = aws_vpc.sre_vpc.cidr_block
}

output "subnet_ids" {
  description = "IDs of the public subnets"
  value       = aws_subnet.public_subnet[*].id
}

output "security_group_id" {
  description = "ID of the security group"
  value       = aws_security_group.sre_sg.id
}

output "launch_template_id" {
  description = "ID of the launch template"
  value       = aws_launch_template.sre_template.id
}

output "launch_template_latest_version" {
  description = "Latest version of the launch template"
  value       = aws_launch_template.sre_template.latest_version
}

output "autoscaling_group_name" {
  description = "Name of the Auto Scaling Group"
  value       = aws_autoscaling_group.sre_asg.name
}

output "autoscaling_group_arn" {
  description = "ARN of the Auto Scaling Group"
  value       = aws_autoscaling_group.sre_asg.arn
}

output "load_balancer_dns_name" {
  description = "DNS name of the load balancer"
  value       = var.create_load_balancer ? aws_lb.sre_alb[0].dns_name : null
}

output "load_balancer_zone_id" {
  description = "Zone ID of the load balancer"
  value       = var.create_load_balancer ? aws_lb.sre_alb[0].zone_id : null
}

output "load_balancer_arn" {
  description = "ARN of the load balancer"
  value       = var.create_load_balancer ? aws_lb.sre_alb[0].arn : null
}

output "target_group_arn" {
  description = "ARN of the target group"
  value       = var.create_load_balancer ? aws_lb_target_group.sre_tg[0].arn : null
}

output "key_pair_name" {
  description = "Name of the key pair"
  value       = var.create_key_pair ? aws_key_pair.sre_key[0].key_name : var.existing_key_pair
}

output "iam_role_name" {
  description = "Name of the IAM role"
  value       = aws_iam_role.ec2_role.name
}

output "iam_role_arn" {
  description = "ARN of the IAM role"
  value       = aws_iam_role.ec2_role.arn
}

output "instance_profile_name" {
  description = "Name of the instance profile"
  value       = aws_iam_instance_profile.ec2_profile.name
}

# Output for connecting to instances
output "ssh_connection_command" {
  description = "Command to SSH to instances (use with Session Manager for better security)"
  value = var.create_key_pair || var.existing_key_pair != "" ? "aws ssm start-session --target <instance-id>" : "No SSH key configured - use AWS Session Manager"
}

output "application_url" {
  description = "URL to access the application"
  value = var.create_load_balancer ? "http://${aws_lb.sre_alb[0].dns_name}:${var.app_port}" : "Access instances directly via public IP"
}

# Monitoring outputs
output "cloudwatch_log_group" {
  description = "CloudWatch log group name"
  value       = "/aws/ec2/${var.project_name}"
}

# Cost estimation
output "estimated_monthly_cost" {
  description = "Estimated monthly cost (approximate)"
  value = "Instance cost: ~$${var.desired_instances * (var.instance_type == "t3.micro" ? 8.50 : var.instance_type == "t3.small" ? 17.00 : 34.00)} + Load Balancer: ~${var.create_load_balancer ? 16.20 : 0}"
}

# Security information
output "security_recommendations" {
  description = "Security recommendations"
  value = <<-EOT
    1. Restrict SSH access in security group (currently allows 0.0.0.0/0)
    2. Use AWS Session Manager instead of direct SSH
    3. Enable VPC Flow Logs for network monitoring
    4. Configure AWS Config for compliance monitoring
    5. Enable GuardDuty for threat detection
    6. Use AWS Secrets Manager for sensitive data
  EOT
}