#!/bin/bash

# User data script for EC2 instances
# This script runs on instance startup to configure the system

set -euo pipefail

# Variables from Terraform template
PROJECT_NAME="${project_name}"
ENVIRONMENT="${environment}"
APP_PORT="${app_port}"

# Logging function
log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1" | tee -a /var/log/user-data.log
}

log "Starting user data script for $PROJECT_NAME in $ENVIRONMENT"

# Update system packages
log "Updating system packages..."
yum update -y

# Install essential packages
log "Installing essential packages..."
yum install -y \
    htop \
    curl \
    wget \
    git \
    unzip \
    jq \
    nc \
    telnet \
    vim \
    tree \
    awscli

# Install Docker
log "Installing Docker..."
amazon-linux-extras install docker -y
systemctl start docker
systemctl enable docker
usermod -a -G docker ec2-user

# Install Docker Compose
log "Installing Docker Compose..."
curl -L "https://github.com/docker/compose/releases/latest/download/docker-compose-$(uname -s)-$(uname -m)" -o /usr/local/bin/docker-compose
chmod +x /usr/local/bin/docker-compose
ln -sf /usr/local/bin/docker-compose /usr/bin/docker-compose

# Install CloudWatch agent
log "Installing CloudWatch agent..."
wget https://s3.amazonaws.com/amazoncloudwatch-agent/amazon_linux/amd64/latest/amazon-cloudwatch-agent.rpm
rpm -U ./amazon-cloudwatch-agent.rpm

# Configure CloudWatch agent
cat > /opt/aws/amazon-cloudwatch-agent/etc/amazon-cloudwatch-agent.json << EOF
{
    "agent": {
        "metrics_collection_interval": 60,
        "run_as_user": "cwagent"
    },
    "logs": {
        "logs_collected": {
            "files": {
                "collect_list": [
                    {
                        "file_path": "/var/log/messages",
                        "log_group_name": "/aws/ec2/$PROJECT_NAME",
                        "log_stream_name": "{instance_id}/system.log"
                    },
                    {
                        "file_path": "/var/log/user-data.log",
                        "log_group_name": "/aws/ec2/$PROJECT_NAME",
                        "log_stream_name": "{instance_id}/user-data.log"
                    },
                    {
                        "file_path": "/var/log/docker",
                        "log_group_name": "/aws/ec2/$PROJECT_NAME",
                        "log_stream_name": "{instance_id}/docker.log"
                    }
                ]
            }
        }
    },
    "metrics": {
        "namespace": "AWS/EC2/Custom",
        "metrics_collected": {
            "cpu": {
                "measurement": [
                    "cpu_usage_idle",
                    "cpu_usage_iowait",
                    "cpu_usage_user",
                    "cpu_usage_system"
                ],
                "metrics_collection_interval": 60
            },
            "disk": {
                "measurement": [
                    "used_percent"
                ],
                "metrics_collection_interval": 60,
                "resources": [
                    "*"
                ]
            },
            "diskio": {
                "measurement": [
                    "io_time"
                ],
                "metrics_collection_interval": 60,
                "resources": [
                    "*"
                ]
            },
            "mem": {
                "measurement": [
                    "mem_used_percent"
                ],
                "metrics_collection_interval": 60
            },
            "netstat": {
                "measurement": [
                    "tcp_established",
                    "tcp_time_wait"
                ],
                "metrics_collection_interval": 60
            },
            "swap": {
                "measurement": [
                    "swap_used_percent"
                ],
                "metrics_collection_interval": 60
            }
        }
    }
}
EOF

# Start CloudWatch agent
/opt/aws/amazon-cloudwatch-agent/bin/amazon-cloudwatch-agent-ctl \
    -a fetch-config \
    -m ec2 \
    -c file:/opt/aws/amazon-cloudwatch-agent/etc/amazon-cloudwatch-agent.json \
    -s

# Create application directory
log "Setting up application directory..."
mkdir -p /opt/app
chown ec2-user:ec2-user /opt/app

# Create a simple health check application
log "Creating health check application..."
cat > /opt/app/health-server.py << EOF
#!/usr/bin/env python3
import json
import socket
from http.server import HTTPServer, BaseHTTPRequestHandler
from datetime import datetime
import subprocess
import os

class HealthHandler(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path == '/health':
            self.send_response(200)
            self.send_header('Content-type', 'application/json')
            self.end_headers()
            
            # Get system info
            hostname = socket.gethostname()
            timestamp = datetime.now().isoformat()
            
            # Check disk usage
            disk_usage = subprocess.check_output(['df', '-h', '/']).decode('utf-8').split('\n')[1].split()
            
            health_data = {
                'status': 'healthy',
                'timestamp': timestamp,
                'hostname': hostname,
                'instance_id': self.get_instance_id(),
                'environment': '$ENVIRONMENT',
                'project': '$PROJECT_NAME',
                'disk_usage': disk_usage[4],
                'uptime': subprocess.check_output(['uptime']).decode('utf-8').strip()
            }
            
            self.wfile.write(json.dumps(health_data, indent=2).encode('utf-8'))
        
        elif self.path == '/ready':
            self.send_response(200)
            self.send_header('Content-type', 'application/json')
            self.end_headers()
            self.wfile.write(json.dumps({'status': 'ready'}).encode('utf-8'))
        
        else:
            self.send_response(404)
            self.end_headers()
    
    def get_instance_id(self):
        try:
            response = subprocess.check_output([
                'curl', '-s', 'http://169.254.169.254/latest/meta-data/instance-id'
            ], timeout=5)
            return response.decode('utf-8')
        except:
            return 'unknown'
    
    def log_message(self, format, *args):
        pass  # Suppress default logging

if __name__ == '__main__':
    server = HTTPServer(('0.0.0.0', $APP_PORT), HealthHandler)
    print(f'Health server starting on port $APP_PORT...')
    server.serve_forever()
EOF

chmod +x /opt/app/health-server.py

# Create systemd service for health server
log "Creating systemd service for health server..."
cat > /etc/systemd/system/health-server.service << EOF
[Unit]
Description=Health Check Server
After=network.target

[Service]
Type=simple
User=ec2-user
WorkingDirectory=/opt/app
ExecStart=/usr/bin/python3 /opt/app/health-server.py
Restart=always
RestartSec=10

[Install]
WantedBy=multi-user.target
EOF

# Start and enable health server
systemctl daemon-reload
systemctl enable health-server
systemctl start health-server

# Configure log rotation
log "Configuring log rotation..."
cat > /etc/logrotate.d/user-data << EOF
/var/log/user-data.log {
    weekly
    rotate 4
    compress
    delaycompress
    missingok
    notifempty
    create 644 root root
}
EOF

# Install and configure fail2ban for SSH protection
log "Installing fail2ban for SSH protection..."
yum install -y fail2ban
systemctl enable fail2ban
systemctl start fail2ban

# Configure automatic security updates
log "Configuring automatic security updates..."
yum install -y yum-cron
sed -i 's/apply_updates = no/apply_updates = yes/' /etc/yum/yum-cron.conf
systemctl enable yum-cron
systemctl start yum-cron

# Set up monitoring scripts
log "Setting up monitoring scripts..."
mkdir -p /opt/monitoring

cat > /opt/monitoring/system-stats.sh << 'EOF'
#!/bin/bash
# System monitoring script

echo "=== System Stats $(date) ==="
echo "CPU Usage:"
top -bn1 | grep "Cpu(s)" | sed "s/.*, *\([0-9.]*\)%* id.*/\1/" | awk '{print "CPU Usage: " 100 - $1 "%"}'

echo "Memory Usage:"
free -h

echo "Disk Usage:"
df -h

echo "Network Connections:"
netstat -tuln | grep LISTEN

echo "Recent Logs:"
tail -n 5 /var/log/messages
EOF

chmod +x /opt/monitoring/system-stats.sh

# Add monitoring cron job
echo "*/5 * * * * /opt/monitoring/system-stats.sh >> /var/log/system-stats.log 2>&1" | crontab -

# Configure firewall
log "Configuring firewall..."
systemctl enable iptables
systemctl start iptables

# Allow SSH, HTTP, HTTPS, and application port
iptables -A INPUT -p tcp --dport 22 -j ACCEPT
iptables -A INPUT -p tcp --dport 80 -j ACCEPT
iptables -A INPUT -p tcp --dport 443 -j ACCEPT
iptables -A INPUT -p tcp --dport $APP_PORT -j ACCEPT
iptables -A INPUT -m state --state ESTABLISHED,RELATED -j ACCEPT
iptables -A INPUT -i lo -j ACCEPT
iptables -A INPUT -p icmp -j ACCEPT

# Save iptables rules
service iptables save

# Create instance tags using AWS CLI
log "Adding instance tags..."
INSTANCE_ID=$(curl -s http://169.254.169.254/latest/meta-data/instance-id)
REGION=$(curl -s http://169.254.169.254/latest/meta-data/placement/region)

aws ec2 create-tags \
    --region $REGION \
    --resources $INSTANCE_ID \
    --tags \
        Key=Name,Value="$PROJECT_NAME-$ENVIRONMENT-$(date +%s)" \
        Key=Environment,Value="$ENVIRONMENT" \
        Key=Project,Value="$PROJECT_NAME" \
        Key=StartupComplete,Value="$(date '+%Y-%m-%d %H:%M:%S')"

# Final system check
log "Performing final system check..."
systemctl status health-server --no-pager
curl -f http://localhost:$APP_PORT/health || log "WARNING: Health check failed"

# Create completion flag
touch /var/log/user-data-complete
log "User data script completed successfully!"

# Send completion notification to CloudWatch
aws logs create-log-group --log-group-name "/aws/ec2/$PROJECT_NAME" --region $REGION 2>/dev/null || true
log "Instance setup completed for $PROJECT_NAME in $ENVIRONMENT environment"