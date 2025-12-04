# SRE Multi-Cloud Automation Project

A comprehensive Site Reliability Engineering (SRE) toolkit for automating deployments, monitoring, and operations across AWS, Azure, and Google Cloud Platform.

## 📁 Project Structure

```
sre/
├── version-control/          # Git hooks, workflows & branch protection
├── ci-cd-automation/        # CI/CD pipelines for GitHub, GitLab & Jenkins
├── containers-kubernetes/   # Docker & K8s deployment manifests
├── monitoring/             # (Future) Observability & alerting tools
├── logging-observability/  # (Future) Log aggregation & analysis
├── reliability-scaling/    # (Future) Auto-scaling & chaos engineering
└── incident-response/      # (Future) Runbooks & emergency procedures
```

## 🚀 Quick Start

### 1. Version Control Setup
```bash
cd version-control/
./setup-git-hooks.sh                    # Install Git hooks
./branch-protection.sh -r "org/repo" -t "token"  # Configure GitHub protection
```

### 2. CI/CD Pipeline Setup
```bash
cd ci-cd-automation/
# GitHub Actions
cp .github-workflows-ci.yml .github/workflows/ci.yml

# GitLab CI
cp gitlab-ci.yml .gitlab-ci.yml

# Multi-cloud deployment
./deploy-multi-cloud.sh -c aws -e staging -a myapp -t v1.2.3
```

### 3. Container & Kubernetes
```bash
cd containers-kubernetes/
# Build secure container
docker build -f Dockerfile.multi-stage -t myapp:latest .

# Security scan
./container-security.sh -i myapp:latest

# Local development
docker-compose up -d

# Deploy to Kubernetes
kubectl apply -f k8s-deployment.yaml
```

## 🔧 Core Components

### Version Control (`version-control/`)
- **Git Hooks**: Pre-commit security scanning, syntax validation
- **Branch Protection**: Automated GitHub/GitLab protection rules
- **Commit Standards**: Conventional commit message enforcement
- **Security**: Secret detection, large file prevention

**Key Files:**
- `pre-commit-hook.sh` - Security & syntax validation
- `setup-git-hooks.sh` - Hook installation
- `branch-protection.sh` - GitHub protection setup
- `.gitignore` - SRE-specific ignore patterns

### CI/CD Automation (`ci-cd-automation/`)
- **Multi-Platform Pipelines**: GitHub Actions, GitLab CI, Jenkins
- **Security Integration**: Trivy, GitLeaks, SAST scanning
- **Multi-Cloud Testing**: Parallel testing across AWS, Azure, GCP
- **Blue-Green Deployments**: Zero-downtime production deployments

**Key Files:**
- `.github-workflows-ci.yml` - GitHub Actions pipeline
- `gitlab-ci.yml` - GitLab CI configuration
- `jenkins-pipeline.groovy` - Jenkins declarative pipeline
- `deploy-multi-cloud.sh` - Universal deployment script

### Containers & Kubernetes (`containers-kubernetes/`)
- **Secure Containers**: Multi-stage builds, non-root execution
- **Production K8s**: Security policies, auto-scaling, monitoring
- **Multi-Cloud Support**: AWS EKS, Azure AKS, Google GKE
- **Local Development**: Full-stack docker-compose environment

**Key Files:**
- `Dockerfile.multi-stage` - Production-ready container
- `k8s-deployment.yaml` - Complete K8s deployment
- `docker-compose.yml` - Local development stack
- `container-security.sh` - Security scanning tool

## 🔒 Security Features

### Container Security
- ✅ Multi-stage builds with minimal attack surface
- ✅ Non-root user execution
- ✅ Vulnerability scanning with Trivy
- ✅ Secret detection in container layers
- ✅ Read-only root filesystems

### CI/CD Security
- ✅ Secret scanning in repositories
- ✅ Dependency vulnerability checks
- ✅ SAST/DAST integration
- ✅ Signed container images
- ✅ Branch protection enforcement

### Kubernetes Security
- ✅ Pod Security Standards
- ✅ Network policies
- ✅ RBAC configuration
- ✅ Resource limits and quotas
- ✅ Security contexts

## ☁️ Multi-Cloud Support

### Supported Platforms
- **AWS**: EKS, ECR, ALB, CloudWatch
- **Azure**: AKS, ACR, Application Gateway, Monitor
- **GCP**: GKE, GCR, Load Balancer, Operations

### Cloud-Agnostic Features
- Kubernetes deployments work across all platforms
- Helm charts with cloud-specific values
- Universal monitoring and logging integration
- Consistent security policies

## 📊 Built-in Observability

### Monitoring Stack (docker-compose)
- **Prometheus**: Metrics collection and alerting
- **Grafana**: Visualization and dashboards
- **Jaeger**: Distributed tracing
- **nginx**: Load balancing and reverse proxy

### Application Metrics
- Health check endpoints (`/health`, `/ready`)
- Prometheus metrics exposition (`/metrics`)
- Structured logging (JSON format)
- Distributed tracing integration

## 🔄 Deployment Workflows

### Development Flow
1. **Code Commit**: Git hooks validate security & syntax
2. **Pull Request**: CI pipeline runs tests & security scans
3. **Code Review**: Branch protection requires approvals
4. **Merge**: Automated deployment to staging

### Production Flow
1. **Staging Validation**: Full test suite & security scans
2. **Manual Approval**: Production deployment gate
3. **Blue-Green Deploy**: Zero-downtime deployment
4. **Health Validation**: Automated rollback on failure

## 🛠️ Prerequisites

### Required Tools
- Docker & Docker Compose
- kubectl & Helm 3.x
- Cloud CLI tools (`aws`, `az`, `gcloud`)
- Git with hooks support

### Cloud Permissions
- Container registry push/pull access
- Kubernetes cluster admin rights
- Load balancer and networking permissions
- Monitoring and logging service access

## 📚 Usage Examples

### Automated Deployment
```bash
# Deploy to AWS staging
./ci-cd-automation/deploy-multi-cloud.sh \
  --cloud aws \
  --env staging \
  --app myapp \
  --tag v1.2.3

# Deploy to GCP production with dry-run
./ci-cd-automation/deploy-multi-cloud.sh \
  --cloud gcp \
  --env production \
  --app myapp \
  --tag v1.2.3 \
  --dry-run
```

### Security Scanning
```bash
# Scan container for vulnerabilities
./containers-kubernetes/container-security.sh \
  --image myapp:latest \
  --type all \
  --severity CRITICAL

# Repository secret scan
./version-control/pre-commit-hook.sh
```

### Local Development
```bash
# Start full development stack
cd containers-kubernetes/
docker-compose up -d

# Access services
open http://localhost:3000      # Application
open http://localhost:3001      # Grafana
open http://localhost:9090      # Prometheus
open http://localhost:16686     # Jaeger
```

## 🚨 Troubleshooting

### Common Issues
1. **Permission Denied**: Check cloud authentication and RBAC
2. **Image Pull Errors**: Verify registry credentials
3. **Health Check Failures**: Review application startup time
4. **Network Issues**: Validate security groups and firewall rules

### Debug Commands
```bash
# Check pipeline status
kubectl get pods -A
helm list -A

# View application logs
kubectl logs deployment/myapp -n production

# Container debugging
docker exec -it container_name sh
```

## 🤝 Contributing

1. Fork the repository
2. Create feature branch (`git checkout -b feature/amazing-feature`)
3. Commit changes (`git commit -m 'feat: add amazing feature'`)
4. Push branch (`git push origin feature/amazing-feature`)
5. Open Pull Request

## 📄 License

This project is licensed under the MIT License - see the LICENSE file for details.

---

**Built for SRE teams** who need reliable, secure, and scalable automation across multiple cloud platforms. 🌥️