#!/bin/bash

set -euo pipefail

# Multi-cloud deployment script for SRE applications
# Supports AWS, Azure, and GCP deployments

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG_FILE="${SCRIPT_DIR}/deployment-config.yaml"

# Default values
CLOUD_PROVIDER=""
ENVIRONMENT="staging"
APP_NAME=""
IMAGE_TAG="latest"
DRY_RUN=false
VERBOSE=false

usage() {
    cat << EOF
Usage: $0 [OPTIONS]

Multi-cloud deployment script for SRE applications.

OPTIONS:
    -c, --cloud PROVIDER    Cloud provider (aws|azure|gcp)
    -e, --env ENVIRONMENT   Environment (staging|production)
    -a, --app APP_NAME      Application name
    -t, --tag TAG           Image tag (default: latest)
    -d, --dry-run          Show what would be deployed without executing
    -v, --verbose          Enable verbose output
    -h, --help             Show this help message

EXAMPLES:
    $0 -c aws -e staging -a myapp -t v1.2.3
    $0 -c gcp -e production -a api-service --dry-run
    $0 --cloud azure --env staging --app frontend --verbose

PREREQUISITES:
    - kubectl configured for target cluster
    - Cloud provider CLI installed and configured
    - Helm 3.x installed
    - Docker registry access configured

EOF
}

log() {
    local level=$1
    shift
    local timestamp=$(date '+%Y-%m-%d %H:%M:%S')
    case $level in
        INFO)  echo "[$timestamp] ℹ️  $*" ;;
        WARN)  echo "[$timestamp] ⚠️  $*" ;;
        ERROR) echo "[$timestamp] ❌ $*" >&2 ;;
        SUCCESS) echo "[$timestamp] ✅ $*" ;;
        DEBUG) [[ $VERBOSE == true ]] && echo "[$timestamp] 🐛 $*" ;;
    esac
}

validate_prerequisites() {
    local missing_tools=()
    
    command -v kubectl >/dev/null || missing_tools+=("kubectl")
    command -v helm >/dev/null || missing_tools+=("helm")
    command -v docker >/dev/null || missing_tools+=("docker")
    
    case $CLOUD_PROVIDER in
        aws)
            command -v aws >/dev/null || missing_tools+=("aws-cli")
            ;;
        azure)
            command -v az >/dev/null || missing_tools+=("azure-cli")
            ;;
        gcp)
            command -v gcloud >/dev/null || missing_tools+=("gcloud")
            ;;
    esac
    
    if [[ ${#missing_tools[@]} -gt 0 ]]; then
        log ERROR "Missing required tools: ${missing_tools[*]}"
        log INFO "Please install the missing tools and try again."
        exit 1
    fi
}

get_cluster_context() {
    case $CLOUD_PROVIDER in
        aws)
            echo "arn:aws:eks:us-west-2:123456789012:cluster/${APP_NAME}-${ENVIRONMENT}"
            ;;
        azure)
            echo "${APP_NAME}-${ENVIRONMENT}-aks"
            ;;
        gcp)
            echo "gke_project-id_us-central1_${APP_NAME}-${ENVIRONMENT}"
            ;;
    esac
}

validate_cluster_access() {
    local cluster_context=$(get_cluster_context)
    
    log INFO "Validating cluster access for $CLOUD_PROVIDER..."
    
    if ! kubectl cluster-info --context="$cluster_context" >/dev/null 2>&1; then
        log ERROR "Cannot access cluster: $cluster_context"
        log INFO "Please check your kubeconfig and cluster credentials."
        exit 1
    fi
    
    log SUCCESS "Cluster access validated"
}

deploy_to_kubernetes() {
    local namespace="${APP_NAME}-${ENVIRONMENT}"
    local cluster_context=$(get_cluster_context)
    
    log INFO "Deploying $APP_NAME to $CLOUD_PROVIDER ($ENVIRONMENT)"
    
    if [[ $DRY_RUN == true ]]; then
        log INFO "DRY RUN: Would deploy with the following configuration:"
        cat << EOF
        Cloud Provider: $CLOUD_PROVIDER
        Environment: $ENVIRONMENT
        Application: $APP_NAME
        Image Tag: $IMAGE_TAG
        Namespace: $namespace
        Cluster Context: $cluster_context
EOF
        return 0
    fi
    
    # Create namespace if it doesn't exist
    kubectl create namespace "$namespace" --dry-run=client -o yaml | \
        kubectl apply --context="$cluster_context" -f -
    
    # Deploy using Helm
    helm upgrade --install "$APP_NAME" ./helm-chart \
        --namespace "$namespace" \
        --kube-context "$cluster_context" \
        --set image.tag="$IMAGE_TAG" \
        --set environment="$ENVIRONMENT" \
        --set cloudProvider="$CLOUD_PROVIDER" \
        --values "values-${CLOUD_PROVIDER}.yaml" \
        --values "values-${ENVIRONMENT}.yaml" \
        --wait \
        --timeout=600s
    
    # Verify deployment
    kubectl rollout status deployment/"$APP_NAME" \
        --namespace "$namespace" \
        --context "$cluster_context" \
        --timeout=300s
    
    # Get service endpoints
    local service_info
    service_info=$(kubectl get svc "$APP_NAME" \
        --namespace "$namespace" \
        --context "$cluster_context" \
        -o jsonpath='{.status.loadBalancer.ingress[0].hostname}{.status.loadBalancer.ingress[0].ip}')
    
    if [[ -n $service_info ]]; then
        log SUCCESS "Deployment completed! Service available at: $service_info"
    else
        log WARN "Deployment completed, but service endpoint not yet available"
    fi
}

setup_monitoring() {
    local namespace="${APP_NAME}-${ENVIRONMENT}"
    local cluster_context=$(get_cluster_context)
    
    log INFO "Setting up monitoring and alerting..."
    
    # Deploy ServiceMonitor for Prometheus
    cat << EOF | kubectl apply --context="$cluster_context" -f -
apiVersion: monitoring.coreos.com/v1
kind: ServiceMonitor
metadata:
  name: $APP_NAME
  namespace: $namespace
  labels:
    app: $APP_NAME
    environment: $ENVIRONMENT
spec:
  selector:
    matchLabels:
      app: $APP_NAME
  endpoints:
  - port: metrics
    interval: 30s
    path: /metrics
EOF

    # Create PodDisruptionBudget
    cat << EOF | kubectl apply --context="$cluster_context" -f -
apiVersion: policy/v1
kind: PodDisruptionBudget
metadata:
  name: $APP_NAME
  namespace: $namespace
spec:
  minAvailable: 50%
  selector:
    matchLabels:
      app: $APP_NAME
EOF

    log SUCCESS "Monitoring setup completed"
}

run_health_checks() {
    local namespace="${APP_NAME}-${ENVIRONMENT}"
    local cluster_context=$(get_cluster_context)
    
    log INFO "Running health checks..."
    
    # Check pod readiness
    local ready_pods
    ready_pods=$(kubectl get pods \
        --namespace "$namespace" \
        --context "$cluster_context" \
        --selector "app=$APP_NAME" \
        --field-selector status.phase=Running \
        --no-headers | wc -l)
    
    if [[ $ready_pods -eq 0 ]]; then
        log ERROR "No running pods found for $APP_NAME"
        kubectl get pods --namespace "$namespace" --context "$cluster_context" --selector "app=$APP_NAME"
        exit 1
    fi
    
    # HTTP health check
    local service_url
    service_url=$(kubectl get svc "$APP_NAME" \
        --namespace "$namespace" \
        --context "$cluster_context" \
        -o jsonpath='{.status.loadBalancer.ingress[0].hostname}{.status.loadBalancer.ingress[0].ip}')
    
    if [[ -n $service_url ]]; then
        if curl -f -s "http://$service_url/health" >/dev/null; then
            log SUCCESS "Health check passed"
        else
            log WARN "Health check endpoint not responding"
        fi
    fi
    
    log SUCCESS "Health checks completed"
}

cleanup_old_deployments() {
    local namespace="${APP_NAME}-${ENVIRONMENT}"
    local cluster_context=$(get_cluster_context)
    
    log INFO "Cleaning up old resources..."
    
    # Remove old ReplicaSets
    kubectl delete replicaset \
        --namespace "$namespace" \
        --context "$cluster_context" \
        --selector "app=$APP_NAME" \
        --field-selector status.replicas=0 \
        --ignore-not-found=true
    
    # Clean up old ConfigMaps (keep last 5)
    local old_configs
    old_configs=$(kubectl get configmap \
        --namespace "$namespace" \
        --context "$cluster_context" \
        --selector "app=$APP_NAME" \
        --sort-by=.metadata.creationTimestamp \
        --output=name | head -n -5)
    
    if [[ -n $old_configs ]]; then
        echo "$old_configs" | xargs -r kubectl delete \
            --namespace "$namespace" \
            --context "$cluster_context"
    fi
    
    log SUCCESS "Cleanup completed"
}

main() {
    while [[ $# -gt 0 ]]; do
        case $1 in
            -c|--cloud)
                CLOUD_PROVIDER="$2"
                shift 2
                ;;
            -e|--env)
                ENVIRONMENT="$2"
                shift 2
                ;;
            -a|--app)
                APP_NAME="$2"
                shift 2
                ;;
            -t|--tag)
                IMAGE_TAG="$2"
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
    if [[ -z $CLOUD_PROVIDER || -z $APP_NAME ]]; then
        log ERROR "Cloud provider and app name are required"
        usage
        exit 1
    fi
    
    if [[ ! $CLOUD_PROVIDER =~ ^(aws|azure|gcp)$ ]]; then
        log ERROR "Invalid cloud provider: $CLOUD_PROVIDER"
        log INFO "Supported providers: aws, azure, gcp"
        exit 1
    fi
    
    if [[ ! $ENVIRONMENT =~ ^(staging|production)$ ]]; then
        log ERROR "Invalid environment: $ENVIRONMENT"
        log INFO "Supported environments: staging, production"
        exit 1
    fi
    
    log INFO "Starting deployment process..."
    log INFO "Cloud: $CLOUD_PROVIDER | Environment: $ENVIRONMENT | App: $APP_NAME | Tag: $IMAGE_TAG"
    
    validate_prerequisites
    validate_cluster_access
    deploy_to_kubernetes
    
    if [[ $DRY_RUN == false ]]; then
        setup_monitoring
        run_health_checks
        cleanup_old_deployments
        
        log SUCCESS "Deployment completed successfully! 🚀"
        log INFO "Application: $APP_NAME"
        log INFO "Environment: $ENVIRONMENT"
        log INFO "Cloud Provider: $CLOUD_PROVIDER"
        log INFO "Image Tag: $IMAGE_TAG"
    fi
}

main "$@"