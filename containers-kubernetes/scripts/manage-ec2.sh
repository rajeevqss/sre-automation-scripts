#!/bin/bash

# EC2 management script for SRE operations
# Provides common operations for managing EC2 instances

set -euo pipefail

# Default values
REGION="us-west-2"
PROJECT_NAME="sre-automation"
ENVIRONMENT="staging"
ACTION=""
INSTANCE_ID=""
VERBOSE=false

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

usage() {
    cat << EOF
Usage: $0 [OPTIONS] ACTION

AWS EC2 management script for common SRE operations.

ACTIONS:
    list              List instances by project and environment
    start             Start stopped instances
    stop              Stop running instances
    restart           Restart instances
    scale             Scale Auto Scaling Group
    connect           Connect to instance via SSM
    logs              View CloudWatch logs
    health            Check instance health
    backup            Create AMI backup
    monitor           Real-time monitoring
    update            Update instances (rolling)

OPTIONS:
    -r, --region REGION      AWS region [default: us-west-2]
    -p, --project NAME       Project name [default: sre-automation]
    -e, --env ENVIRONMENT    Environment [default: staging]
    -i, --instance ID        Specific instance ID
    -c, --count NUMBER       Instance count for scaling
    -v, --verbose           Enable verbose output
    -h, --help              Show this help message

EXAMPLES:
    # List all instances
    $0 list

    # Start all stopped instances in staging
    $0 -e staging start

    # Stop specific instance
    $0 -i i-1234567890abcdef0 stop

    # Scale ASG to 5 instances
    $0 -e production -c 5 scale

    # Connect to instance
    $0 -i i-1234567890abcdef0 connect

    # View logs
    $0 -e staging logs

    # Check health
    $0 health

EOF
}

log() {
    local level=$1
    shift
    local timestamp=$(date '+%Y-%m-%d %H:%M:%S')
    case $level in
        INFO)  echo -e "[$timestamp] ${BLUE}ℹ️  $*${NC}" ;;
        WARN)  echo -e "[$timestamp] ${YELLOW}⚠️  $*${NC}" ;;
        ERROR) echo -e "[$timestamp] ${RED}❌ $*${NC}" >&2 ;;
        SUCCESS) echo -e "[$timestamp] ${GREEN}✅ $*${NC}" ;;
        DEBUG) [[ $VERBOSE == true ]] && echo -e "[$timestamp] 🐛 $*" ;;
    esac
}

validate_prerequisites() {
    command -v aws >/dev/null || { log ERROR "AWS CLI not found"; exit 1; }
    command -v jq >/dev/null || { log ERROR "jq not found"; exit 1; }
    
    # Check AWS credentials
    if ! aws sts get-caller-identity >/dev/null 2>&1; then
        log ERROR "AWS credentials not configured"
        exit 1
    fi
}

get_instances() {
    local state_filter="${1:-*}"
    
    if [[ -n $INSTANCE_ID ]]; then
        aws ec2 describe-instances \
            --instance-ids "$INSTANCE_ID" \
            --region "$REGION" \
            --query 'Reservations[*].Instances[*]' \
            --output json 2>/dev/null || echo "[]"
    else
        local filters="Name=tag:Project,Values=$PROJECT_NAME Name=tag:Environment,Values=$ENVIRONMENT"
        [[ $state_filter != "*" ]] && filters="$filters Name=instance-state-name,Values=$state_filter"
        
        aws ec2 describe-instances \
            --filters $filters \
            --region "$REGION" \
            --query 'Reservations[*].Instances[*]' \
            --output json
    fi
}

list_instances() {
    log INFO "Listing EC2 instances for project: $PROJECT_NAME, environment: $ENVIRONMENT"
    
    local instances
    instances=$(get_instances)
    
    if [[ $(echo "$instances" | jq '. | length') -eq 0 ]]; then
        log INFO "No instances found"
        return
    fi
    
    echo
    printf "%-20s %-15s %-15s %-15s %-20s %-15s\n" "Instance ID" "Name" "Type" "State" "Public IP" "Launch Time"
    printf "%-20s %-15s %-15s %-15s %-20s %-15s\n" "$(printf '%*s' 20 | tr ' ' '-')" "$(printf '%*s' 15 | tr ' ' '-')" "$(printf '%*s' 15 | tr ' ' '-')" "$(printf '%*s' 15 | tr ' ' '-')" "$(printf '%*s' 20 | tr ' ' '-')" "$(printf '%*s' 15 | tr ' ' '-')"
    
    echo "$instances" | jq -r '.[] | [
        .InstanceId,
        (.Tags[]? | select(.Key=="Name").Value // "N/A"),
        .InstanceType,
        .State.Name,
        (.PublicIpAddress // "N/A"),
        (.LaunchTime | split(".")[0] | strptime("%Y-%m-%dT%H:%M:%S") | strftime("%Y-%m-%d %H:%M"))
    ] | @tsv' | while IFS=$'\t' read -r id name type state ip launch; do
        printf "%-20s %-15s %-15s %-15s %-20s %-15s\n" "$id" "$name" "$type" "$state" "$ip" "$launch"
    done
    
    echo
    local count
    count=$(echo "$instances" | jq '. | length')
    log INFO "Total instances: $count"
}

start_instances() {
    log INFO "Starting stopped instances..."
    
    local instances
    instances=$(get_instances "stopped")
    local instance_ids
    instance_ids=$(echo "$instances" | jq -r '.[].InstanceId' | tr '\n' ' ')
    
    if [[ -z $instance_ids ]]; then
        log INFO "No stopped instances found"
        return
    fi
    
    log INFO "Starting instances: $instance_ids"
    aws ec2 start-instances --instance-ids $instance_ids --region "$REGION"
    
    log INFO "Waiting for instances to start..."
    aws ec2 wait instance-running --instance-ids $instance_ids --region "$REGION"
    log SUCCESS "Instances started successfully"
}

stop_instances() {
    log INFO "Stopping running instances..."
    
    local instances
    instances=$(get_instances "running")
    local instance_ids
    instance_ids=$(echo "$instances" | jq -r '.[].InstanceId' | tr '\n' ' ')
    
    if [[ -z $instance_ids ]]; then
        log INFO "No running instances found"
        return
    fi
    
    log WARN "Stopping instances: $instance_ids"
    read -p "Are you sure? (y/N): " -n 1 -r
    echo
    if [[ ! $REPLY =~ ^[Yy]$ ]]; then
        log INFO "Operation cancelled"
        return
    fi
    
    aws ec2 stop-instances --instance-ids $instance_ids --region "$REGION"
    
    log INFO "Waiting for instances to stop..."
    aws ec2 wait instance-stopped --instance-ids $instance_ids --region "$REGION"
    log SUCCESS "Instances stopped successfully"
}

restart_instances() {
    log INFO "Restarting instances..."
    
    local instances
    instances=$(get_instances "running")
    local instance_ids
    instance_ids=$(echo "$instances" | jq -r '.[].InstanceId' | tr '\n' ' ')
    
    if [[ -z $instance_ids ]]; then
        log INFO "No running instances found"
        return
    fi
    
    log WARN "Restarting instances: $instance_ids"
    aws ec2 reboot-instances --instance-ids $instance_ids --region "$REGION"
    log SUCCESS "Restart command sent to instances"
}

scale_asg() {
    local desired_capacity="${1:-}"
    
    if [[ -z $desired_capacity ]]; then
        log ERROR "Desired capacity is required for scaling. Use -c option"
        exit 1
    fi
    
    local asg_name="${PROJECT_NAME}-${ENVIRONMENT}-asg"
    
    log INFO "Scaling Auto Scaling Group '$asg_name' to $desired_capacity instances..."
    
    # Check if ASG exists
    if ! aws autoscaling describe-auto-scaling-groups \
        --auto-scaling-group-names "$asg_name" \
        --region "$REGION" >/dev/null 2>&1; then
        log ERROR "Auto Scaling Group '$asg_name' not found"
        exit 1
    fi
    
    aws autoscaling update-auto-scaling-group \
        --auto-scaling-group-name "$asg_name" \
        --desired-capacity "$desired_capacity" \
        --region "$REGION"
    
    log SUCCESS "Auto Scaling Group scaled to $desired_capacity instances"
    
    # Show ASG status
    aws autoscaling describe-auto-scaling-groups \
        --auto-scaling-group-names "$asg_name" \
        --region "$REGION" \
        --query 'AutoScalingGroups[0].[AutoScalingGroupName,MinSize,MaxSize,DesiredCapacity,Instances[].InstanceId]' \
        --output table
}

connect_to_instance() {
    if [[ -z $INSTANCE_ID ]]; then
        log ERROR "Instance ID is required for connection. Use -i option"
        exit 1
    fi
    
    log INFO "Connecting to instance $INSTANCE_ID via AWS Systems Manager..."
    
    # Check if instance exists and is running
    local state
    state=$(aws ec2 describe-instances \
        --instance-ids "$INSTANCE_ID" \
        --region "$REGION" \
        --query 'Reservations[0].Instances[0].State.Name' \
        --output text 2>/dev/null || echo "not-found")
    
    if [[ $state == "not-found" ]]; then
        log ERROR "Instance $INSTANCE_ID not found"
        exit 1
    fi
    
    if [[ $state != "running" ]]; then
        log ERROR "Instance $INSTANCE_ID is not running (state: $state)"
        exit 1
    fi
    
    aws ssm start-session --target "$INSTANCE_ID" --region "$REGION"
}

view_logs() {
    log INFO "Viewing CloudWatch logs for project: $PROJECT_NAME"
    
    local log_group="/aws/ec2/$PROJECT_NAME"
    local start_time
    start_time=$(date -d '1 hour ago' --iso-8601)
    
    # Check if log group exists
    if ! aws logs describe-log-groups \
        --log-group-name-prefix "$log_group" \
        --region "$REGION" \
        --query 'logGroups[0].logGroupName' \
        --output text >/dev/null 2>&1; then
        log WARN "Log group $log_group not found"
        return
    fi
    
    log INFO "Showing logs from the last hour..."
    aws logs filter-log-events \
        --log-group-name "$log_group" \
        --start-time "$(date -d '1 hour ago' +%s)000" \
        --region "$REGION" \
        --query 'events[*].[logStreamName,message]' \
        --output text | head -50
}

check_health() {
    log INFO "Checking health of instances..."
    
    local instances
    instances=$(get_instances "running")
    
    if [[ $(echo "$instances" | jq '. | length') -eq 0 ]]; then
        log INFO "No running instances found"
        return
    fi
    
    echo
    printf "%-20s %-15s %-20s %-15s %-15s\n" "Instance ID" "Health Check" "System Status" "Instance Status" "Application"
    printf "%-20s %-15s %-20s %-15s %-15s\n" "$(printf '%*s' 20 | tr ' ' '-')" "$(printf '%*s' 15 | tr ' ' '-')" "$(printf '%*s' 20 | tr ' ' '-')" "$(printf '%*s' 15 | tr ' ' '-')" "$(printf '%*s' 15 | tr ' ' '-')"
    
    echo "$instances" | jq -r '.[].InstanceId' | while read -r instance_id; do
        # Get instance status
        local status
        status=$(aws ec2 describe-instance-status \
            --instance-ids "$instance_id" \
            --region "$REGION" \
            --query 'InstanceStatuses[0].[SystemStatus.Status,InstanceStatus.Status]' \
            --output text 2>/dev/null || echo "N/A N/A")
        
        local system_status instance_status
        read -r system_status instance_status <<< "$status"
        
        # Get public IP for health check
        local public_ip
        public_ip=$(echo "$instances" | jq -r --arg id "$instance_id" '.[] | select(.InstanceId==$id) | .PublicIpAddress // empty')
        
        local app_health="N/A"
        if [[ -n $public_ip ]]; then
            if curl -f -s "http://$public_ip:8080/health" >/dev/null 2>&1; then
                app_health="Healthy"
            else
                app_health="Unhealthy"
            fi
        fi
        
        printf "%-20s %-15s %-20s %-15s %-15s\n" \
            "$instance_id" \
            "EC2" \
            "$system_status" \
            "$instance_status" \
            "$app_health"
    done
}

backup_instances() {
    log INFO "Creating AMI backups..."
    
    local instances
    instances=$(get_instances "running")
    
    if [[ $(echo "$instances" | jq '. | length') -eq 0 ]]; then
        log INFO "No running instances found"
        return
    fi
    
    echo "$instances" | jq -r '.[].InstanceId' | while read -r instance_id; do
        local ami_name="${PROJECT_NAME}-${ENVIRONMENT}-backup-$(date +%Y%m%d-%H%M%S)"
        
        log INFO "Creating AMI backup for instance $instance_id..."
        local ami_id
        ami_id=$(aws ec2 create-image \
            --instance-id "$instance_id" \
            --name "$ami_name" \
            --description "Automated backup for $PROJECT_NAME-$ENVIRONMENT" \
            --no-reboot \
            --region "$REGION" \
            --query 'ImageId' \
            --output text)
        
        # Tag the AMI
        aws ec2 create-tags \
            --resources "$ami_id" \
            --tags \
                Key=Project,Value="$PROJECT_NAME" \
                Key=Environment,Value="$ENVIRONMENT" \
                Key=BackupDate,Value="$(date --iso-8601)" \
                Key=SourceInstance,Value="$instance_id" \
            --region "$REGION"
        
        log SUCCESS "AMI backup created: $ami_id"
    done
}

monitor_instances() {
    log INFO "Starting real-time monitoring (press Ctrl+C to stop)..."
    
    while true; do
        clear
        echo "=== SRE Instance Monitor - $(date) ==="
        echo "Project: $PROJECT_NAME | Environment: $ENVIRONMENT"
        echo
        
        list_instances
        echo
        check_health
        
        echo
        echo "Press Ctrl+C to stop monitoring..."
        sleep 30
    done
}

update_instances() {
    log INFO "Performing rolling update of instances..."
    
    local asg_name="${PROJECT_NAME}-${ENVIRONMENT}-asg"
    
    # Trigger instance refresh
    aws autoscaling start-instance-refresh \
        --auto-scaling-group-name "$asg_name" \
        --preferences MinHealthyPercentage=50,InstanceWarmup=300 \
        --region "$REGION"
    
    log SUCCESS "Rolling update initiated"
    log INFO "Monitor progress with: aws autoscaling describe-instance-refreshes --auto-scaling-group-name $asg_name"
}

main() {
    while [[ $# -gt 0 ]]; do
        case $1 in
            -r|--region)
                REGION="$2"
                shift 2
                ;;
            -p|--project)
                PROJECT_NAME="$2"
                shift 2
                ;;
            -e|--env)
                ENVIRONMENT="$2"
                shift 2
                ;;
            -i|--instance)
                INSTANCE_ID="$2"
                shift 2
                ;;
            -c|--count)
                DESIRED_CAPACITY="$2"
                shift 2
                ;;
            -v|--verbose)
                VERBOSE=true
                shift
                ;;
            -h|--help)
                usage
                exit 0
                ;;
            list|start|stop|restart|scale|connect|logs|health|backup|monitor|update)
                ACTION="$1"
                shift
                ;;
            *)
                log ERROR "Unknown option: $1"
                usage
                exit 1
                ;;
        esac
    done
    
    if [[ -z $ACTION ]]; then
        log ERROR "Action is required"
        usage
        exit 1
    fi
    
    validate_prerequisites
    
    log INFO "EC2 Management - Action: $ACTION | Project: $PROJECT_NAME | Environment: $ENVIRONMENT"
    
    case $ACTION in
        list)     list_instances ;;
        start)    start_instances ;;
        stop)     stop_instances ;;
        restart)  restart_instances ;;
        scale)    scale_asg "$DESIRED_CAPACITY" ;;
        connect)  connect_to_instance ;;
        logs)     view_logs ;;
        health)   check_health ;;
        backup)   backup_instances ;;
        monitor)  monitor_instances ;;
        update)   update_instances ;;
        *)
            log ERROR "Unknown action: $ACTION"
            exit 1
            ;;
    esac
}

main "$@"