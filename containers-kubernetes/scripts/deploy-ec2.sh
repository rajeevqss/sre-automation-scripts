#!/bin/bash

# EC2 deployment script for AWS using Terraform or CloudFormation
# Supports both deployment methods with comprehensive options

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
AWS_DIR="$SCRIPT_DIR/../aws"

# Default values
DEPLOYMENT_METHOD=""
ENVIRONMENT="staging"
PROJECT_NAME="sre-automation"
REGION="us-west-2"
ACTION="deploy"
DRY_RUN=false
VERBOSE=false
KEY_PAIR=""
INSTANCE_TYPE="t3.micro"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

usage() {
    cat << EOF
Usage: $0 [OPTIONS]

AWS EC2 deployment script supporting Terraform and CloudFormation.

OPTIONS:
    -m, --method METHOD     Deployment method (terraform|cloudformation)
    -e, --env ENVIRONMENT   Environment (dev|staging|production) [default: staging]
    -p, --project NAME      Project name [default: sre-automation]
    -r, --region REGION     AWS region [default: us-west-2]
    -a, --action ACTION     Action (deploy|destroy|plan|status) [default: deploy]
    -k, --key-pair NAME     EC2 Key Pair name (required)
    -i, --instance TYPE     Instance type [default: t3.micro]
    -d, --dry-run          Show what would be done without executing
    -v, --verbose          Enable verbose output
    -h, --help             Show this help message

EXAMPLES:
    # Deploy using Terraform
    $0 -m terraform -e staging -k my-key-pair

    # Deploy using CloudFormation  
    $0 -m cloudformation -e production -k prod-key-pair -i t3.small

    # Plan deployment (Terraform only)
    $0 -m terraform -a plan -e staging -k my-key-pair

    # Destroy infrastructure
    $0 -m terraform -a destroy -e staging -k my-key-pair

    # Check status
    $0 -m terraform -a status -e staging

PREREQUISITES:
    - AWS CLI installed and configured
    - Terraform installed (for terraform method)
    - jq installed for JSON processing
    - Valid AWS credentials with EC2 permissions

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
    local missing_tools=()
    
    command -v aws >/dev/null || missing_tools+=("aws-cli")
    command -v jq >/dev/null || missing_tools+=("jq")
    
    if [[ $DEPLOYMENT_METHOD == "terraform" ]]; then
        command -v terraform >/dev/null || missing_tools+=("terraform")
    fi
    
    if [[ ${#missing_tools[@]} -gt 0 ]]; then
        log ERROR "Missing required tools: ${missing_tools[*]}"
        log INFO "Please install the missing tools and try again."
        exit 1
    fi
    
    # Check AWS credentials
    if ! aws sts get-caller-identity >/dev/null 2>&1; then
        log ERROR "AWS credentials not configured. Run 'aws configure'"
        exit 1
    fi
    
    # Validate region
    if ! aws ec2 describe-regions --region-names "$REGION" >/dev/null 2>&1; then
        log ERROR "Invalid AWS region: $REGION"
        exit 1
    fi
}

validate_key_pair() {
    if [[ -z $KEY_PAIR ]]; then
        log ERROR "Key pair name is required. Use -k option or --key-pair"
        exit 1
    fi
    
    if ! aws ec2 describe-key-pairs --key-names "$KEY_PAIR" --region "$REGION" >/dev/null 2>&1; then
        log WARN "Key pair '$KEY_PAIR' not found in region $REGION"
        log INFO "Creating key pair '$KEY_PAIR'..."
        
        if [[ $DRY_RUN == true ]]; then
            log INFO "DRY RUN: Would create key pair $KEY_PAIR"
        else
            # Generate SSH key pair locally
            ssh-keygen -t rsa -b 2048 -f "/tmp/${KEY_PAIR}" -N "" -C "${PROJECT_NAME}-${ENVIRONMENT}"
            
            # Import public key to AWS
            aws ec2 import-key-pair \
                --key-name "$KEY_PAIR" \
                --public-key-material "file:///tmp/${KEY_PAIR}.pub" \
                --region "$REGION"
            
            log SUCCESS "Key pair '$KEY_PAIR' created successfully"
            log INFO "Private key saved to: /tmp/${KEY_PAIR}"
            log WARN "Remember to securely store the private key!"
        fi
    fi
}

terraform_deploy() {
    log INFO "Starting Terraform deployment..."
    
    cd "$AWS_DIR"
    
    # Initialize Terraform
    log INFO "Initializing Terraform..."
    terraform init
    
    # Create terraform.tfvars if it doesn't exist
    if [[ ! -f "terraform.tfvars" ]]; then
        log INFO "Creating terraform.tfvars from template..."
        cat > terraform.tfvars << EOF
aws_region          = "$REGION"
environment         = "$ENVIRONMENT"
project_name        = "$PROJECT_NAME"
instance_type       = "$INSTANCE_TYPE"
existing_key_pair   = "$KEY_PAIR"
create_key_pair     = false
owner              = "$(aws sts get-caller-identity --query Arn --output text | cut -d'/' -f2)"
EOF
    fi
    
    case $ACTION in
        plan)
            log INFO "Running Terraform plan..."
            terraform plan -var-file=terraform.tfvars
            ;;
        deploy)
            if [[ $DRY_RUN == true ]]; then
                log INFO "DRY RUN: Would run terraform apply"
                terraform plan -var-file=terraform.tfvars
            else
                log INFO "Applying Terraform configuration..."
                terraform apply -var-file=terraform.tfvars -auto-approve
                
                # Get outputs
                log SUCCESS "Deployment completed!"
                terraform output
            fi
            ;;
        destroy)
            if [[ $DRY_RUN == true ]]; then
                log INFO "DRY RUN: Would run terraform destroy"
            else
                log WARN "Destroying infrastructure..."
                terraform destroy -var-file=terraform.tfvars -auto-approve
                log SUCCESS "Infrastructure destroyed!"
            fi
            ;;
        status)
            log INFO "Checking Terraform state..."
            terraform show -json | jq -r '.values.root_module.resources[] | select(.type=="aws_autoscaling_group") | "\(.values.name): \(.values.desired_capacity) instances"'
            ;;
    esac
}

cloudformation_deploy() {
    log INFO "Starting CloudFormation deployment..."
    
    local stack_name="${PROJECT_NAME}-${ENVIRONMENT}-stack"
    local template_file="$AWS_DIR/ec2-stack.yaml"
    
    if [[ ! -f "$template_file" ]]; then
        log ERROR "CloudFormation template not found: $template_file"
        exit 1
    fi
    
    case $ACTION in
        plan)
            log INFO "Validating CloudFormation template..."
            aws cloudformation validate-template \
                --template-body "file://$template_file" \
                --region "$REGION"
            log SUCCESS "Template validation successful!"
            ;;
        deploy)
            if [[ $DRY_RUN == true ]]; then
                log INFO "DRY RUN: Would deploy CloudFormation stack $stack_name"
                aws cloudformation validate-template \
                    --template-body "file://$template_file" \
                    --region "$REGION"
            else
                log INFO "Deploying CloudFormation stack: $stack_name"
                
                # Check if stack exists
                if aws cloudformation describe-stacks --stack-name "$stack_name" --region "$REGION" >/dev/null 2>&1; then
                    log INFO "Updating existing stack..."
                    aws cloudformation update-stack \
                        --stack-name "$stack_name" \
                        --template-body "file://$template_file" \
                        --parameters \
                            ParameterKey=ProjectName,ParameterValue="$PROJECT_NAME" \
                            ParameterKey=Environment,ParameterValue="$ENVIRONMENT" \
                            ParameterKey=InstanceType,ParameterValue="$INSTANCE_TYPE" \
                            ParameterKey=KeyPairName,ParameterValue="$KEY_PAIR" \
                        --capabilities CAPABILITY_NAMED_IAM \
                        --region "$REGION"
                else
                    log INFO "Creating new stack..."
                    aws cloudformation create-stack \
                        --stack-name "$stack_name" \
                        --template-body "file://$template_file" \
                        --parameters \
                            ParameterKey=ProjectName,ParameterValue="$PROJECT_NAME" \
                            ParameterKey=Environment,ParameterValue="$ENVIRONMENT" \
                            ParameterKey=InstanceType,ParameterValue="$INSTANCE_TYPE" \
                            ParameterKey=KeyPairName,ParameterValue="$KEY_PAIR" \
                        --capabilities CAPABILITY_NAMED_IAM \
                        --region "$REGION"
                fi
                
                # Wait for stack completion
                log INFO "Waiting for stack deployment to complete..."
                aws cloudformation wait stack-create-complete \
                    --stack-name "$stack_name" \
                    --region "$REGION" || \
                aws cloudformation wait stack-update-complete \
                    --stack-name "$stack_name" \
                    --region "$REGION"
                
                # Get outputs
                log SUCCESS "Stack deployment completed!"
                aws cloudformation describe-stacks \
                    --stack-name "$stack_name" \
                    --region "$REGION" \
                    --query 'Stacks[0].Outputs[*].[OutputKey,OutputValue]' \
                    --output table
            fi
            ;;
        destroy)
            if [[ $DRY_RUN == true ]]; then
                log INFO "DRY RUN: Would delete CloudFormation stack $stack_name"
            else
                log WARN "Deleting CloudFormation stack: $stack_name"
                aws cloudformation delete-stack \
                    --stack-name "$stack_name" \
                    --region "$REGION"
                
                log INFO "Waiting for stack deletion to complete..."
                aws cloudformation wait stack-delete-complete \
                    --stack-name "$stack_name" \
                    --region "$REGION"
                
                log SUCCESS "Stack deleted successfully!"
            fi
            ;;
        status)
            log INFO "Checking CloudFormation stack status..."
            aws cloudformation describe-stacks \
                --stack-name "$stack_name" \
                --region "$REGION" \
                --query 'Stacks[0].[StackName,StackStatus]' \
                --output table 2>/dev/null || \
            log INFO "Stack $stack_name not found"
            ;;
    esac
}

get_instance_info() {
    log INFO "Getting EC2 instance information..."
    
    local instances
    instances=$(aws ec2 describe-instances \
        --filters "Name=tag:Project,Values=$PROJECT_NAME" \
                  "Name=tag:Environment,Values=$ENVIRONMENT" \
                  "Name=instance-state-name,Values=running" \
        --region "$REGION" \
        --query 'Reservations[*].Instances[*].[InstanceId,InstanceType,PublicIpAddress,Tags[?Key==`Name`].Value|[0]]' \
        --output table)
    
    if [[ -n $instances ]]; then
        echo "$instances"
        
        # Show how to connect
        log INFO "To connect to instances:"
        aws ec2 describe-instances \
            --filters "Name=tag:Project,Values=$PROJECT_NAME" \
                      "Name=tag:Environment,Values=$ENVIRONMENT" \
                      "Name=instance-state-name,Values=running" \
            --region "$REGION" \
            --query 'Reservations[*].Instances[*].InstanceId' \
            --output text | while read -r instance_id; do
            echo "  aws ssm start-session --target $instance_id --region $REGION"
        done
    else
        log INFO "No running instances found for project: $PROJECT_NAME, environment: $ENVIRONMENT"
    fi
}

main() {
    while [[ $# -gt 0 ]]; do
        case $1 in
            -m|--method)
                DEPLOYMENT_METHOD="$2"
                shift 2
                ;;
            -e|--env)
                ENVIRONMENT="$2"
                shift 2
                ;;
            -p|--project)
                PROJECT_NAME="$2"
                shift 2
                ;;
            -r|--region)
                REGION="$2"
                shift 2
                ;;
            -a|--action)
                ACTION="$2"
                shift 2
                ;;
            -k|--key-pair)
                KEY_PAIR="$2"
                shift 2
                ;;
            -i|--instance)
                INSTANCE_TYPE="$2"
                shift 2
                ;;
            -d|--dry-run)
                DRY_RUN=true
                shift
                ;;
            -v|--verbose)
                VERBOSE=true
                shift
                ;;
            -h|--help)
                usage
                exit 0
                ;;
            *)
                log ERROR "Unknown option: $1"
                usage
                exit 1
                ;;
        esac
    done
    
    # Validate required parameters
    if [[ -z $DEPLOYMENT_METHOD ]]; then
        log ERROR "Deployment method is required. Use -m terraform or -m cloudformation"
        usage
        exit 1
    fi
    
    if [[ ! $DEPLOYMENT_METHOD =~ ^(terraform|cloudformation)$ ]]; then
        log ERROR "Invalid deployment method: $DEPLOYMENT_METHOD"
        log INFO "Valid methods: terraform, cloudformation"
        exit 1
    fi
    
    if [[ ! $ACTION =~ ^(deploy|destroy|plan|status)$ ]]; then
        log ERROR "Invalid action: $ACTION"
        log INFO "Valid actions: deploy, destroy, plan, status"
        exit 1
    fi
    
    log INFO "Starting EC2 deployment process..."
    log INFO "Method: $DEPLOYMENT_METHOD | Environment: $ENVIRONMENT | Region: $REGION"
    log INFO "Project: $PROJECT_NAME | Action: $ACTION | Instance Type: $INSTANCE_TYPE"
    
    validate_prerequisites
    
    if [[ $ACTION != "status" ]]; then
        validate_key_pair
    fi
    
    # Execute deployment method
    case $DEPLOYMENT_METHOD in
        terraform)
            terraform_deploy
            ;;
        cloudformation)
            cloudformation_deploy
            ;;
    esac
    
    # Show instance information after deployment
    if [[ $ACTION == "deploy" && $DRY_RUN == false ]] || [[ $ACTION == "status" ]]; then
        echo
        get_instance_info
    fi
    
    log SUCCESS "EC2 deployment process completed! 🚀"
}

main "$@"