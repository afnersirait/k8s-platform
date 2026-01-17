# Production-Grade Kubernetes Platform

A self-healing, production-ready Kubernetes platform featuring auto-scaling, service mesh, centralized logging (ELK), monitoring (Prometheus/Grafana), and GitOps CI/CD with ArgoCD.

## 🏗️ Architecture Overview

This platform provides a complete enterprise-grade Kubernetes infrastructure with:

- **Infrastructure as Code**: Terraform for cloud-agnostic cluster provisioning
- **Service Mesh**: Istio for traffic management, security, and observability
- **Monitoring**: Prometheus + Grafana with custom dashboards and alerts
- **Logging**: ELK Stack (Elasticsearch, Logstash, Kibana) for centralized log aggregation
- **GitOps CI/CD**: ArgoCD for declarative continuous deployment
- **Auto-scaling**: HPA, VPA, and Cluster Autoscaler for dynamic resource management
- **Security**: Pod Security Standards, Network Policies, RBAC, and Secret Management
- **High Availability**: Multi-zone deployment with self-healing capabilities

## 📁 Repository Structure

```
k8s-platform/
├── terraform/                    # Infrastructure as Code
│   ├── modules/                  # Reusable Terraform modules
│   │   ├── eks/                  # AWS EKS cluster module
│   │   ├── gke/                  # GCP GKE cluster module
│   │   ├── aks/                  # Azure AKS cluster module
│   │   └── networking/           # VPC and networking
│   └── environments/             # Environment-specific configs
│       ├── dev/
│       ├── staging/
│       └── production/
├── kubernetes/                   # Kubernetes manifests
│   ├── core/                     # Core platform services
│   │   ├── namespaces/
│   │   ├── rbac/
│   │   └── network-policies/
│   ├── monitoring/               # Prometheus & Grafana
│   ├── logging/                  # ELK Stack
│   ├── service-mesh/             # Istio configuration
│   ├── argocd/                   # ArgoCD setup
│   ├── autoscaling/              # HPA, VPA, Cluster Autoscaler
│   └── security/                 # Security policies
├── applications/                 # Sample applications
│   ├── demo-app/                 # Microservices demo
│   └── helm-charts/              # Custom Helm charts
├── scripts/                      # Automation scripts
├── docs/                         # Documentation
└── .github/                      # GitHub Actions workflows
```

## 🚀 Quick Start

### Prerequisites

- `kubectl` >= 1.28
- `terraform` >= 1.6
- `helm` >= 3.12
- `argocd` CLI
- Cloud provider CLI (aws-cli, gcloud, or az)
- `istioctl` >= 1.20

### 1. Provision Infrastructure

```bash
# Choose your cloud provider
cd terraform/environments/dev

# Initialize Terraform
terraform init

# Review the plan
terraform plan

# Apply infrastructure
terraform apply
```

### 2. Configure kubectl

```bash
# AWS EKS
aws eks update-kubeconfig --name k8s-platform-dev --region us-west-2

# GCP GKE
gcloud container clusters get-credentials k8s-platform-dev --region us-central1

# Azure AKS
az aks get-credentials --resource-group k8s-platform-dev --name k8s-platform-dev
```

### 3. Deploy Platform Components

```bash
# Deploy in order
./scripts/deploy-platform.sh
```

This will install:
1. Core namespaces and RBAC
2. Istio service mesh
3. Prometheus & Grafana monitoring
4. ELK logging stack
5. ArgoCD for GitOps
6. Auto-scaling components

### 4. Access Platform Services

```bash
# ArgoCD UI
kubectl port-forward svc/argocd-server -n argocd 8080:443
# Access: https://localhost:8080
# User: admin
# Password: kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath="{.data.password}" | base64 -d

# Grafana UI
kubectl port-forward svc/grafana -n monitoring 3000:80
# Access: http://localhost:3000
# User: admin
# Password: kubectl get secret -n monitoring grafana -o jsonpath="{.data.admin-password}" | base64 -d

# Kibana UI
kubectl port-forward svc/kibana -n logging 5601:5601
# Access: http://localhost:5601

# Prometheus UI
kubectl port-forward svc/prometheus-server -n monitoring 9090:80
# Access: http://localhost:9090
```

## 🔧 Features

### Self-Healing

- **Liveness & Readiness Probes**: Automatic container restart on failures
- **Pod Disruption Budgets**: Maintain availability during updates
- **Node Auto-Repair**: Automatic node replacement on failures
- **ReplicaSets**: Ensure desired pod count is maintained

### Auto-Scaling

- **Horizontal Pod Autoscaler (HPA)**: Scale pods based on CPU/memory/custom metrics
- **Vertical Pod Autoscaler (VPA)**: Optimize resource requests/limits
- **Cluster Autoscaler**: Add/remove nodes based on demand
- **KEDA**: Event-driven autoscaling for specific workloads

### Monitoring & Observability

- **Prometheus**: Metrics collection and alerting
- **Grafana**: Visualization dashboards
- **Jaeger**: Distributed tracing (via Istio)
- **Kiali**: Service mesh observability
- **AlertManager**: Alert routing and management

### Centralized Logging

- **Elasticsearch**: Log storage and indexing
- **Logstash**: Log processing and transformation
- **Kibana**: Log visualization and analysis
- **Filebeat**: Log shipping from nodes

### Service Mesh (Istio)

- **Traffic Management**: Canary deployments, A/B testing, circuit breaking
- **Security**: mTLS, authorization policies
- **Observability**: Automatic metrics, logs, and traces
- **Resilience**: Retries, timeouts, fault injection

### GitOps CI/CD

- **ArgoCD**: Declarative GitOps continuous delivery
- **App of Apps Pattern**: Manage multiple applications
- **Automated Sync**: Auto-deploy on git commits
- **Rollback**: Easy rollback to previous versions

### Security

- **Pod Security Standards**: Enforce security best practices
- **Network Policies**: Micro-segmentation
- **RBAC**: Role-based access control
- **Secret Management**: Sealed Secrets / External Secrets Operator
- **Image Scanning**: Trivy for vulnerability scanning
- **OPA/Gatekeeper**: Policy enforcement

## 📊 Monitoring & Alerts

### Pre-configured Dashboards

- Cluster Overview
- Node Metrics
- Pod Metrics
- Istio Service Mesh
- Application Performance
- Resource Utilization

### Alert Rules

- High CPU/Memory usage
- Pod crash loops
- Node not ready
- Persistent volume issues
- Certificate expiration
- API server errors

## 🔐 Security Best Practices

- All secrets encrypted at rest
- mTLS between services via Istio
- Network policies for pod-to-pod communication
- RBAC with least privilege principle
- Regular security scanning
- Audit logging enabled
- Pod Security Standards enforced

## 📖 Documentation

- [Architecture Details](docs/architecture.md)
- [Deployment Guide](docs/deployment.md)
- [Operations Runbook](docs/runbook.md)
- [Troubleshooting](docs/troubleshooting.md)
- [Security Guide](docs/security.md)
- [Monitoring Guide](docs/monitoring.md)
- [Disaster Recovery](docs/disaster-recovery.md)

## 🧪 Testing

```bash
# Run integration tests
./scripts/test-platform.sh

# Load testing
./scripts/load-test.sh

# Chaos engineering
./scripts/chaos-test.sh
```

## 🔄 Upgrade Strategy

```bash
# Update platform components
./scripts/upgrade-platform.sh

# Rollback if needed
./scripts/rollback-platform.sh
```

## 📈 Scalability

- Supports clusters from 3 to 1000+ nodes
- Horizontal scaling for all platform components
- Multi-region deployment ready
- Handles 10,000+ pods per cluster

## 🌍 Multi-Cloud Support

This platform supports deployment on:
- **AWS** (EKS)
- **GCP** (GKE)
- **Azure** (AKS)
- **On-Premises** (kubeadm/kubespray)

## 🤝 Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md) for guidelines.

## 🙏 Acknowledgments

Built with industry-leading open-source tools:
- Kubernetes
- Terraform
- Istio
- Prometheus
- Grafana
- Elasticsearch
- ArgoCD

## 📞 Support

- Documentation: [docs/](docs/)
- Issues: GitHub Issues
- Discussions: GitHub Discussions

---

**Note**: This is a production-grade platform. Always test in non-production environments first.
