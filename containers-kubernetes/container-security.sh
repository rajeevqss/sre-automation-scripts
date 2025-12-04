#!/bin/bash

# Container security scanning and hardening script

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
IMAGE_NAME=""
SCAN_TYPE="all"
OUTPUT_FORMAT="table"
SEVERITY="HIGH,CRITICAL"

usage() {
    cat << EOF
Usage: $0 [OPTIONS]

Container security scanning and hardening script.

OPTIONS:
    -i, --image IMAGE       Container image to scan (required)
    -t, --type TYPE         Scan type (vuln|secret|config|all) [default: all]
    -f, --format FORMAT     Output format (table|json|sarif) [default: table]
    -s, --severity LEVEL    Severity filter (LOW,MEDIUM,HIGH,CRITICAL) [default: HIGH,CRITICAL]
    -h, --help             Show this help message

EXAMPLES:
    $0 -i nginx:latest
    $0 -i myapp:v1.2.3 -t vuln -f json
    $0 -i redis:alpine --severity CRITICAL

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
    esac
}

check_dependencies() {
    local missing_tools=()
    
    command -v docker >/dev/null || missing_tools+=("docker")
    command -v trivy >/dev/null || missing_tools+=("trivy")
    
    if [[ ${#missing_tools[@]} -gt 0 ]]; then
        log ERROR "Missing required tools: ${missing_tools[*]}"
        log INFO "Install Trivy: curl -sfL https://raw.githubusercontent.com/aquasecurity/trivy/main/contrib/install.sh | sh"
        exit 1
    fi
}

scan_vulnerabilities() {
    log INFO "Scanning for vulnerabilities in $IMAGE_NAME..."
    
    trivy image \
        --severity "$SEVERITY" \
        --format "$OUTPUT_FORMAT" \
        --quiet \
        "$IMAGE_NAME"
}

scan_secrets() {
    log INFO "Scanning for secrets in $IMAGE_NAME..."
    
    trivy image \
        --scanners secret \
        --format "$OUTPUT_FORMAT" \
        --quiet \
        "$IMAGE_NAME"
}

scan_config() {
    log INFO "Scanning configuration in $IMAGE_NAME..."
    
    trivy image \
        --scanners config \
        --format "$OUTPUT_FORMAT" \
        --quiet \
        "$IMAGE_NAME"
}

generate_security_report() {
    local report_file="security-report-$(echo "$IMAGE_NAME" | tr '/:' '-')-$(date +%Y%m%d-%H%M%S).json"
    
    log INFO "Generating comprehensive security report..."
    
    trivy image \
        --format json \
        --output "$report_file" \
        --severity "$SEVERITY" \
        "$IMAGE_NAME"
    
    log SUCCESS "Security report saved to: $report_file"
}

check_base_image() {
    log INFO "Analyzing base image security..."
    
    # Extract base image from Dockerfile if available
    if [[ -f "Dockerfile" ]]; then
        local base_image
        base_image=$(grep -i "^FROM" Dockerfile | head -1 | awk '{print $2}')
        
        if [[ -n $base_image ]]; then
            log INFO "Base image detected: $base_image"
            trivy image --severity CRITICAL --quiet "$base_image"
        fi
    fi
}

security_best_practices() {
    log INFO "Checking security best practices..."
    
    # Check if running as root
    local user_check
    user_check=$(docker inspect "$IMAGE_NAME" --format '{{.Config.User}}' 2>/dev/null || echo "")
    
    if [[ -z $user_check || $user_check == "0" || $user_check == "root" ]]; then
        log WARN "Image runs as root user - security risk!"
        log INFO "Recommendation: Use USER instruction in Dockerfile"
    else
        log SUCCESS "Image runs as non-root user: $user_check"
    fi
    
    # Check for health check
    local health_check
    health_check=$(docker inspect "$IMAGE_NAME" --format '{{.Config.Healthcheck}}' 2>/dev/null || echo "")
    
    if [[ $health_check == "<nil>" ]]; then
        log WARN "No health check configured"
        log INFO "Recommendation: Add HEALTHCHECK instruction to Dockerfile"
    else
        log SUCCESS "Health check configured"
    fi
    
    # Check exposed ports
    local ports
    ports=$(docker inspect "$IMAGE_NAME" --format '{{range $port, $conf := .Config.ExposedPorts}}{{$port}} {{end}}' 2>/dev/null || echo "")
    
    if [[ -n $ports ]]; then
        log INFO "Exposed ports: $ports"
        
        # Check for privileged ports
        if echo "$ports" | grep -E "(22|80|443|8080)" >/dev/null; then
            log WARN "Common/privileged ports exposed - review necessity"
        fi
    fi
}

container_hardening_recommendations() {
    cat << 'EOF'

🔒 CONTAINER SECURITY RECOMMENDATIONS:

Dockerfile Best Practices:
  ✓ Use specific image tags instead of 'latest'
  ✓ Use multi-stage builds to reduce attack surface
  ✓ Run as non-root user (USER directive)
  ✓ Use COPY instead of ADD when possible
  ✓ Minimize layers and clean up package managers
  ✓ Add health checks (HEALTHCHECK directive)
  ✓ Use .dockerignore to exclude sensitive files

Runtime Security:
  ✓ Run with read-only root filesystem
  ✓ Drop all capabilities, add only necessary ones
  ✓ Use security profiles (AppArmor/SELinux)
  ✓ Limit resources (CPU/Memory)
  ✓ Use network policies in Kubernetes
  ✓ Enable container image scanning in CI/CD

Kubernetes Security:
  ✓ Use Pod Security Standards
  ✓ Configure resource quotas and limits
  ✓ Use NetworkPolicies for network segmentation
  ✓ Enable RBAC and least privilege access
  ✓ Use service meshes for mTLS
  ✓ Regular security audits and compliance checks

EOF
}

main() {
    while [[ $# -gt 0 ]]; do
        case $1 in
            -i|--image)
                IMAGE_NAME="$2"
                shift 2
                ;;
            -t|--type)
                SCAN_TYPE="$2"
                shift 2
                ;;
            -f|--format)
                OUTPUT_FORMAT="$2"
                shift 2
                ;;
            -s|--severity)
                SEVERITY="$2"
                shift 2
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
    
    if [[ -z $IMAGE_NAME ]]; then
        log ERROR "Image name is required"
        usage
        exit 1
    fi
    
    if [[ ! $SCAN_TYPE =~ ^(vuln|secret|config|all)$ ]]; then
        log ERROR "Invalid scan type: $SCAN_TYPE"
        exit 1
    fi
    
    log INFO "Starting container security analysis for: $IMAGE_NAME"
    
    check_dependencies
    
    case $SCAN_TYPE in
        vuln)
            scan_vulnerabilities
            ;;
        secret)
            scan_secrets
            ;;
        config)
            scan_config
            ;;
        all)
            scan_vulnerabilities
            echo
            scan_secrets
            echo
            scan_config
            echo
            check_base_image
            echo
            security_best_practices
            ;;
    esac
    
    if [[ $OUTPUT_FORMAT == "json" ]]; then
        generate_security_report
    fi
    
    container_hardening_recommendations
    
    log SUCCESS "Container security analysis completed!"
}

main "$@"