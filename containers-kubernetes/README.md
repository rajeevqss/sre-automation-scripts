# Containers & Kubernetes

This directory contains Docker configurations, Kubernetes manifests, and container security tools for SRE deployments across multiple cloud platforms.

## Files

### Docker Configuration
- **`Dockerfile.multi-stage`**: Production-ready multi-stage Dockerfile with security best practices
- **`.dockerignore`**: Optimized dockerignore for SRE applications
- **`docker-compose.yml`**: Complete stack with app, database, monitoring, and observability

### Kubernetes Manifests
- **`k8s-deployment.yaml`**: Production Kubernetes deployment with security, monitoring, and auto-scaling
- **`helm-chart-values.yaml`**: Helm chart values for configurable deployments

### Security & Tools
- **`container-security.sh`**: Container security scanning and hardening script

## Quick Start

### 1. Build Secure Container
```bash
# Build multi-stage image
docker build -f Dockerfile.multi-stage -t sre-app:latest .

# Run security scan
./container-security.sh -i sre-app:latest
```

### 2. Local Development
```bash
# Start full stack locally
docker-compose up -d

# Check services
docker-compose ps
```

### 3. Deploy to Kubernetes
```bash
# Apply manifests
kubectl apply -f k8s-deployment.yaml

# Check deployment
kubectl get pods -n sre-production
kubectl get svc -n sre-production
```

## Docker Security Features

### Multi-Stage Build Benefits
- ✅ Reduced image size (production stage only includes runtime dependencies)
- ✅ Security scanning stage for CI/CD integration  
- ✅ Non-root user execution
- ✅ Proper signal handling with dumb-init
- ✅ Health checks configured

### Security Hardening
```dockerfile
# Non-root user
USER nextjs

# Read-only root filesystem support
COPY --chown=nextjs:nodejs /app/build ./build

# Health checks
HEALTHCHECK --interval=30s --timeout=3s CMD curl -f http://localhost:3000/health
```

## Kubernetes Security Features

### Pod Security
- ✅ SecurityContext with non-root user
- ✅ Read-only root filesystem
- ✅ Capability dropping
- ✅ Resource limits and requests
- ✅ Pod Security Standards compliance

### High Availability
- ✅ Pod anti-affinity rules
- ✅ PodDisruptionBudget (50% minimum)
- ✅ HorizontalPodAutoscaler
- ✅ Rolling update strategy
- ✅ Health checks (liveness, readiness, startup)

### Observability
- ✅ Prometheus metrics scraping
- ✅ Distributed tracing with Jaeger
- ✅ Structured logging
- ✅ Resource monitoring

## Container Security Scanning

Use the security scanner for comprehensive analysis:

```bash
# Full security scan
./container-security.sh -i nginx:latest

# Vulnerability scan only
./container-security.sh -i myapp:v1.2.3 -t vuln -f json

# Critical vulnerabilities only
./container-security.sh -i redis:alpine --severity CRITICAL
```

### Security Checks Include
- 🔍 Vulnerability scanning (CVE detection)
- 🔍 Secret detection in layers
- 🔍 Configuration security analysis
- 🔍 Base image security assessment
- 🔍 Runtime security best practices

## Multi-Cloud Kubernetes

### AWS EKS Configuration
```yaml
annotations:
  service.beta.kubernetes.io/aws-load-balancer-type: "nlb"
  eks.amazonaws.com/role-arn: arn:aws:iam::123456789012:role/sre-app-role
```

### Azure AKS Configuration  
```yaml
annotations:
  service.beta.kubernetes.io/azure-load-balancer-internal: "false"
  azure.workload.identity/client-id: "12345678-1234-1234-1234-123456789012"
```

### Google GKE Configuration
```yaml
annotations:
  cloud.google.com/neg: '{"ingress": true}'
  iam.gke.io/gcp-service-account: sre-app@project-id.iam.gserviceaccount.com
```

## Helm Deployment

```bash
# Install with custom values
helm install sre-app ./helm-chart \
  --values helm-chart-values.yaml \
  --set image.tag=v1.2.3 \
  --set environment=production

# Upgrade deployment
helm upgrade sre-app ./helm-chart \
  --values helm-chart-values.yaml \
  --set image.tag=v1.2.4

# Rollback if needed
helm rollback sre-app 1
```

## Monitoring Stack

The docker-compose includes full observability:
- **Prometheus**: Metrics collection (http://localhost:9090)
- **Grafana**: Visualization (http://localhost:3001)
- **Jaeger**: Distributed tracing (http://localhost:16686)

### Access Credentials
- Grafana: admin / grafana_admin
- PostgreSQL: postgres / password  
- Redis: redis_password

## Troubleshooting

### Common Issues
1. **Image pull errors**: Verify registry authentication
2. **Health check failures**: Check application startup time
3. **Resource constraints**: Review CPU/memory limits
4. **Network connectivity**: Validate service discovery

### Debug Commands
```bash
# Check container logs
docker logs sre-app
kubectl logs deployment/sre-app -n sre-production

# Shell into container
docker exec -it sre-app sh
kubectl exec -it deployment/sre-app -n sre-production -- sh

# Check resource usage
docker stats
kubectl top pods -n sre-production
```