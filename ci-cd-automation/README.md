# CI/CD & Automation

This directory contains CI/CD pipeline templates and automation scripts for multi-cloud deployments and SRE operations.

## Files

### Pipeline Templates
- **`.github-workflows-ci.yml`**: GitHub Actions pipeline with security scanning, testing, and deployment
- **`gitlab-ci.yml`**: GitLab CI pipeline with parallel testing across cloud providers
- **`jenkins-pipeline.groovy`**: Jenkins pipeline with blue-green deployments and comprehensive reporting

### Deployment Scripts
- **`deploy-multi-cloud.sh`**: Universal deployment script supporting AWS, Azure, and GCP
- **`.yamllint.yml`**: YAML linting configuration for CI/CD files

## Quick Start

### 1. GitHub Actions Setup
```bash
# Copy to your repository
cp .github-workflows-ci.yml .github/workflows/ci.yml

# Configure secrets in GitHub:
# - GITHUB_TOKEN (automatically provided)
# - DOCKER_REGISTRY_TOKEN (for private registries)
```

### 2. GitLab CI Setup
```bash
# Copy to repository root
cp gitlab-ci.yml .gitlab-ci.yml

# Configure CI/CD variables in GitLab:
# - KUBECONFIG_STAGING (base64 encoded)
# - KUBECONFIG_PRODUCTION (base64 encoded)
```

### 3. Jenkins Pipeline Setup
```groovy
// Create new Pipeline job in Jenkins
// Use Pipeline script from SCM
// Point to jenkins-pipeline.groovy
```

## Multi-Cloud Deployment

The deployment script supports AWS EKS, Azure AKS, and Google GKE:

```bash
# Deploy to AWS staging
./deploy-multi-cloud.sh -c aws -e staging -a myapp -t v1.2.3

# Deploy to Azure production
./deploy-multi-cloud.sh -c azure -e production -a api-service -t latest

# Dry run for GCP
./deploy-multi-cloud.sh -c gcp -e staging -a frontend --dry-run
```

### Prerequisites
- `kubectl` configured for target clusters
- Cloud CLI tools installed (`aws`, `az`, `gcloud`)
- Helm 3.x installed
- Docker registry access

## Pipeline Features

### Security
- ✅ Secret scanning with GitLeaks
- ✅ Vulnerability scanning with Trivy
- ✅ Container image security scanning
- ✅ SARIF report generation

### Quality Assurance
- ✅ Shell script linting (ShellCheck)
- ✅ YAML validation (yamllint)
- ✅ Terraform validation and formatting
- ✅ Dockerfile linting (Hadolint)

### Testing
- ✅ Multi-cloud parallel testing
- ✅ Unit and integration tests
- ✅ Load testing (production only)
- ✅ Smoke tests post-deployment

### Deployment
- ✅ Multi-platform Docker builds (AMD64, ARM64)
- ✅ Blue-green deployments
- ✅ Automated rollback on failure
- ✅ Health checks and monitoring setup
- ✅ Slack/Teams notifications

## Configuration

### Environment Variables
```bash
# Required for cloud deployments
export AWS_REGION=us-west-2
export AZURE_RESOURCE_GROUP=sre-rg
export GCP_PROJECT_ID=my-project
export GCP_ZONE=us-central1-a

# Optional
export DOCKER_REGISTRY=your-registry.com
export HELM_CHART_PATH=./helm-chart
export NOTIFICATION_SLACK_WEBHOOK=https://hooks.slack.com/...
```

### Helm Values
Create environment-specific values files:
- `values-staging.yaml`
- `values-production.yaml`
- `values-aws.yaml`
- `values-azure.yaml`
- `values-gcp.yaml`

## Monitoring Integration

Pipelines automatically set up:
- ServiceMonitor for Prometheus scraping
- PodDisruptionBudgets for availability
- Resource cleanup policies
- Health check endpoints

## Troubleshooting

### Common Issues
1. **Authentication failures**: Verify cloud CLI authentication
2. **Cluster access**: Check kubeconfig and network connectivity
3. **Image pull errors**: Validate registry credentials
4. **Deployment timeouts**: Increase timeout values in scripts

### Debug Commands
```bash
# Check cluster connectivity
kubectl cluster-info

# Verify Helm installation
helm list -A

# Debug deployment issues
kubectl describe pod <pod-name> -n <namespace>
kubectl logs <pod-name> -n <namespace>
```