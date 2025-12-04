# AWS EC2 Deployment

This directory contains Terraform and CloudFormation templates for deploying small, cost-effective EC2 instances with auto-scaling, load balancing, and comprehensive monitoring.

## 📁 Files Overview

### Infrastructure as Code
- **`main.tf`**: Complete Terraform configuration with VPC, EC2, ALB, and Auto Scaling
- **`variables.tf`**: Configurable variables with validation and defaults
- **`outputs.tf`**: Useful outputs including URLs, ARNs, and connection info
- **`terraform.tfvars.example`**: Example configuration file

### CloudFormation
- **`ec2-stack.yaml`**: Complete CloudFormation template with same features as Terraform
- **`user-data.sh`**: Instance initialization script with monitoring and health checks

### Management Scripts
- **`../scripts/deploy-ec2.sh`**: Universal deployment script supporting both Terraform and CloudFormation
- **`../scripts/manage-ec2.sh`**: Instance management script for common SRE operations

## 🚀 Quick Start

### Option 1: Using Terraform

```bash
# Navigate to AWS directory
cd aws/

# Copy and customize variables
cp terraform.tfvars.example terraform.tfvars
vim terraform.tfvars

# Initialize and deploy
terraform init
terraform plan
terraform apply

# Clean up
terraform destroy
```

### Option 2: Using CloudFormation

```bash
# Deploy using AWS CLI
aws cloudformation create-stack \
  --stack-name sre-automation-staging \
  --template-body file://ec2-stack.yaml \
  --parameters \
    ParameterKey=ProjectName,ParameterValue=sre-automation \
    ParameterKey=Environment,ParameterValue=staging \
    ParameterKey=KeyPairName,ParameterValue=your-key-pair \
  --capabilities CAPABILITY_NAMED_IAM \
  --region us-west-2
```

### Option 3: Using Deployment Script

```bash
# Deploy with Terraform
../scripts/deploy-ec2.sh -m terraform -e staging -k your-key-pair

# Deploy with CloudFormation
../scripts/deploy-ec2.sh -m cloudformation -e production -k prod-key-pair -i t3.small

# Check status
../scripts/deploy-ec2.sh -m terraform -a status -e staging
```

## ⚙️ Configuration Options

### Instance Types (Cost-Optimized)
- **t3.micro**: $8.50/month (~1 vCPU, 1GB RAM) - Default
- **t3.small**: $17.00/month (~2 vCPU, 2GB RAM)
- **t3.medium**: $34.00/month (~2 vCPU, 4GB RAM)
- **t3a.micro**: $7.65/month (AMD processors)

### Key Configuration Variables

```hcl
# terraform.tfvars
aws_region          = "us-west-2"
environment         = "staging"
project_name        = "sre-automation"
instance_type       = "t3.micro"
min_instances       = 1
max_instances       = 3
desired_instances   = 2
allowed_cidr_blocks = ["10.0.0.0/8"]  # Restrict SSH access
create_load_balancer = true
app_port            = 8080
```

## 🏗️ Architecture

```
Internet Gateway
       |
   Load Balancer (ALB)
       |
   Auto Scaling Group
   /               \
Subnet 1         Subnet 2
 (AZ-a)           (AZ-b)
    |               |
EC2 Instance    EC2 Instance
```

### Components Created

#### Networking
- **VPC**: 10.0.0.0/16 (configurable)
- **Public Subnets**: 2 subnets across AZs
- **Internet Gateway**: Internet access
- **Security Group**: HTTP/HTTPS/SSH/Custom ports

#### Compute
- **Launch Template**: Instance configuration template
- **Auto Scaling Group**: 1-3 instances (configurable)
- **Application Load Balancer**: Traffic distribution
- **Target Group**: Health check configuration

#### Security & Management
- **IAM Role**: EC2 with SSM and CloudWatch permissions
- **Key Pair**: SSH access (created if needed)
- **Security Groups**: Least privilege access

#### Monitoring
- **CloudWatch Agent**: System and application metrics
- **CloudWatch Logs**: Centralized logging
- **Health Checks**: Application and infrastructure

## 🔧 Management Operations

Use the management script for common operations:

```bash
# List all instances
../scripts/manage-ec2.sh list

# Check health status  
../scripts/manage-ec2.sh health

# Scale to 5 instances
../scripts/manage-ec2.sh -c 5 scale

# Connect to specific instance
../scripts/manage-ec2.sh -i i-1234567890abcdef0 connect

# View recent logs
../scripts/manage-ec2.sh logs

# Create AMI backups
../scripts/manage-ec2.sh backup

# Real-time monitoring
../scripts/manage-ec2.sh monitor
```

## 🔒 Security Features

### Built-in Security
- ✅ **Non-root execution**: Health app runs as ec2-user
- ✅ **IMDSv2 enforced**: Instance metadata security
- ✅ **Security Groups**: Minimal required ports only
- ✅ **IAM least privilege**: Only necessary permissions
- ✅ **Encrypted storage**: EBS encryption enabled
- ✅ **VPC isolation**: Private networking

### Security Best Practices
```bash
# Restrict SSH access (in terraform.tfvars)
allowed_cidr_blocks = ["10.0.0.0/8", "192.168.1.0/24"]

# Use Session Manager instead of direct SSH
aws ssm start-session --target i-1234567890abcdef0

# Enable GuardDuty for threat detection
aws guardduty create-detector --enable
```

## 📊 Monitoring & Logging

### Built-in Monitoring
- **CloudWatch Metrics**: CPU, Memory, Disk, Network
- **Custom Metrics**: Application-specific metrics
- **Health Endpoints**: `/health` and `/ready` checks
- **System Logs**: /var/log/messages, user-data, docker logs

### Health Check Application
Each instance runs a Python health server on port 8080:

```bash
# Check application health
curl http://<instance-public-ip>:8080/health

# Sample response
{
  "status": "healthy",
  "timestamp": "2024-01-15T10:30:00",
  "hostname": "ip-10-0-1-100",
  "environment": "staging",
  "project": "sre-automation"
}
```

## 💰 Cost Optimization

### Monthly Cost Estimates
```
t3.micro instances:
- 2 instances: ~$17/month
- Load Balancer: ~$16/month
- Total: ~$33/month

t3.small instances:
- 2 instances: ~$34/month  
- Load Balancer: ~$16/month
- Total: ~$50/month
```

### Cost-Saving Tips
1. **Use Spot Instances**: 70% cost savings
2. **Right-size instances**: Start with t3.micro
3. **Schedule instances**: Stop dev/staging overnight
4. **Use reserved instances**: For production workloads
5. **Monitor usage**: CloudWatch billing alarms

## 🚨 Troubleshooting

### Common Issues

#### 1. Key Pair Not Found
```bash
# Check if key pair exists
aws ec2 describe-key-pairs --region us-west-2

# Create new key pair
../scripts/deploy-ec2.sh -m terraform -e staging -k new-key-pair
```

#### 2. Health Check Failures
```bash
# Check if health server is running
../scripts/manage-ec2.sh -i i-1234567890abcdef0 connect
sudo systemctl status health-server

# View health server logs
sudo journalctl -u health-server -f
```

#### 3. Load Balancer 503 Errors
```bash
# Check target group health
aws elbv2 describe-target-health \
  --target-group-arn arn:aws:elasticloadbalancing:... \
  --region us-west-2

# Check security groups allow ALB traffic
aws ec2 describe-security-groups --region us-west-2
```

#### 4. Instance Launch Failures
```bash
# Check Auto Scaling activities
aws autoscaling describe-scaling-activities \
  --auto-scaling-group-name sre-automation-staging-asg \
  --region us-west-2

# Check user-data logs
../scripts/manage-ec2.sh logs
```

### Debug Commands

```bash
# Check instance status
aws ec2 describe-instance-status --region us-west-2

# View CloudWatch logs
aws logs tail /aws/ec2/sre-automation --follow

# Check Auto Scaling Group status
aws autoscaling describe-auto-scaling-groups \
  --auto-scaling-group-names sre-automation-staging-asg

# Test connectivity
telnet <load-balancer-dns> 80
curl -v http://<load-balancer-dns>/health
```

## 🔄 Deployment Patterns

### Blue-Green Deployment
```bash
# Deploy new version
../scripts/deploy-ec2.sh -m terraform -e staging -k my-key

# Health check new instances
../scripts/manage-ec2.sh health

# Update load balancer target group
# Switch traffic when ready
```

### Rolling Updates
```bash
# Trigger rolling update
../scripts/manage-ec2.sh update

# Monitor progress
aws autoscaling describe-instance-refreshes \
  --auto-scaling-group-name sre-automation-staging-asg
```

### Scaling Operations
```bash
# Scale up for traffic
../scripts/manage-ec2.sh -c 5 scale

# Scale down after peak
../scripts/manage-ec2.sh -c 2 scale

# Auto-scaling based on CPU
# (Already configured in templates)
```

## 📋 Maintenance

### Regular Tasks
1. **Weekly**: Check instance health and costs
2. **Monthly**: Update AMIs and security patches
3. **Quarterly**: Review and optimize instance sizes
4. **As needed**: Backup critical instances

### Automation Scripts
```bash
# Automated backup (run via cron)
../scripts/manage-ec2.sh backup

# Cost monitoring
aws ce get-cost-and-usage \
  --time-period Start=2024-01-01,End=2024-01-31 \
  --granularity MONTHLY \
  --metrics BlendedCost
```

This infrastructure provides a solid foundation for SRE workloads with built-in monitoring, security, and cost optimization. 🚀