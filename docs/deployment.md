# Deployment Guide

## Prerequisites

### Required Tools

Install the following tools before deployment:

```bash
# kubectl (Kubernetes CLI)
curl -LO "https://dl.k8s.io/release/$(curl -L -s https://dl.k8s.io/release/stable.txt)/bin/darwin/amd64/kubectl"
chmod +x kubectl
sudo mv kubectl /usr/local/bin/

# Terraform
brew install terraform

# Helm
brew install helm

# AWS CLI (for EKS)
brew install awscli

# istioctl
curl -L https://istio.io/downloadIstio | sh -
cd istio-*
export PATH=$PWD/bin:$PATH

# ArgoCD CLI
brew install argocd

# jq (JSON processor)
brew install jq
```

### Cloud Provider Setup

#### AWS (EKS)

```bash
# Configure AWS credentials
aws configure

# Create S3 bucket for Terraform state
aws s3 mb s3://k8s-platform-terraform-state --region us-west-2

# Create DynamoDB table for state locking
aws dynamodb create-table \
  --table-name k8s-platform-terraform-locks \
  --attribute-definitions AttributeName=LockID,AttributeType=S \
  --key-schema AttributeName=LockID,KeyType=HASH \
  --provisioned-throughput ReadCapacityUnits=5,WriteCapacityUnits=5 \
  --region us-west-2
```

## Step-by-Step Deployment

### 1. Clone Repository

```bash
git clone https://github.com/your-org/k8s-platform.git
cd k8s-platform
```

### 2. Deploy Infrastructure

```bash
cd terraform/environments/dev

# Copy example variables
cp terraform.tfvars.example terraform.tfvars

# Edit variables as needed
vim terraform.tfvars

# Initialize Terraform
terraform init

# Review planned changes
terraform plan

# Apply infrastructure
terraform apply

# Save outputs
terraform output > ../../../outputs.txt
```

**Expected Duration**: 15-20 minutes

### 3. Configure kubectl

```bash
# For AWS EKS
aws eks update-kubeconfig --name k8s-platform-dev --region us-west-2

# Verify connection
kubectl cluster-info
kubectl get nodes
```

### 4. Deploy Platform Components

#### Option A: Automated Deployment (Recommended)

```bash
cd ../../../
./scripts/deploy-platform.sh
```

**Expected Duration**: 30-45 minutes

#### Option B: Manual Deployment

##### 4.1 Core Components

```bash
kubectl apply -f kubernetes/core/namespaces/namespaces.yaml
kubectl apply -f kubernetes/core/rbac/
kubectl apply -f kubernetes/core/network-policies/
```

##### 4.2 Metrics Server

```bash
kubectl apply -f kubernetes/autoscaling/metrics-server.yaml
kubectl rollout status deployment/metrics-server -n kube-system
```

##### 4.3 Istio Service Mesh

```bash
# Install Istio
istioctl install -f kubernetes/service-mesh/istio/istio-operator.yaml -y

# Apply configurations
kubectl apply -f kubernetes/service-mesh/istio/peer-authentication.yaml
kubectl apply -f kubernetes/service-mesh/istio/destination-rule.yaml
kubectl apply -f kubernetes/service-mesh/jaeger/deployment.yaml

# Verify
kubectl get pods -n istio-system
```

##### 4.4 Monitoring Stack

```bash
# Add Helm repository
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
helm repo update

# Install Prometheus + Grafana
helm upgrade --install prometheus prometheus-community/kube-prometheus-stack \
  --namespace monitoring \
  --create-namespace \
  --values kubernetes/monitoring/prometheus/values.yaml \
  --wait

# Apply custom rules
kubectl apply -f kubernetes/monitoring/prometheus/alerting-rules.yaml
kubectl apply -f kubernetes/monitoring/prometheus/service-monitor.yaml

# Get Grafana password
kubectl get secret -n monitoring prometheus-grafana \
  -o jsonpath="{.data.admin-password}" | base64 -d
```

##### 4.5 Logging Stack

```bash
# Deploy Elasticsearch
kubectl apply -f kubernetes/logging/elasticsearch/statefulset.yaml

# Wait for Elasticsearch
kubectl rollout status statefulset/elasticsearch -n logging --timeout=600s

# Deploy Kibana and Fluentd
kubectl apply -f kubernetes/logging/kibana/deployment.yaml
kubectl apply -f kubernetes/logging/fluentd/daemonset.yaml
```

##### 4.6 ArgoCD

```bash
# Create namespace
kubectl create namespace argocd

# Install ArgoCD
kubectl apply -n argocd -f https://raw.githubusercontent.com/argoproj/argo-cd/stable/manifests/install.yaml

# Apply custom configurations
kubectl apply -f kubernetes/argocd/install.yaml

# Get admin password
kubectl -n argocd get secret argocd-initial-admin-secret \
  -o jsonpath="{.data.password}" | base64 -d
```

##### 4.7 Auto-scaling

```bash
# Cluster Autoscaler
kubectl apply -f kubernetes/autoscaling/cluster-autoscaler.yaml

# VPA
helm repo add fairwinds-stable https://charts.fairwinds.com/stable
helm upgrade --install vpa fairwinds-stable/vpa --namespace kube-system
```

##### 4.8 Security Components

```bash
kubectl apply -f kubernetes/security/pod-security-standards.yaml
kubectl apply -f kubernetes/security/network-policies.yaml
kubectl apply -f kubernetes/security/sealed-secrets.yaml
```

### 5. Verify Deployment

```bash
# Run test suite
./scripts/test-platform.sh

# Check all pods
kubectl get pods --all-namespaces

# Check services
kubectl get svc --all-namespaces
```

### 6. Access Platform Services

#### Grafana (Monitoring)

```bash
kubectl port-forward svc/prometheus-grafana -n monitoring 3000:80
```

Open: http://localhost:3000
- Username: `admin`
- Password: (from step 4.4)

#### Kibana (Logging)

```bash
kubectl port-forward svc/kibana -n logging 5601:5601
```

Open: http://localhost:5601

#### ArgoCD

```bash
kubectl port-forward svc/argocd-server -n argocd 8080:443
```

Open: https://localhost:8080
- Username: `admin`
- Password: (from step 4.6)

#### Prometheus

```bash
kubectl port-forward svc/prometheus-kube-prometheus-prometheus -n monitoring 9090:9090
```

Open: http://localhost:9090

#### Jaeger (Tracing)

```bash
kubectl port-forward svc/jaeger-query -n istio-system 16686:16686
```

Open: http://localhost:16686

### 7. Deploy Sample Application

```bash
kubectl apply -f applications/demo-app/deployment.yaml

# Verify deployment
kubectl get pods -n demo

# Test application
kubectl port-forward svc/demo-app -n demo 8080:8080
curl http://localhost:8080
```

## Post-Deployment Configuration

### Configure ArgoCD Applications

```bash
# Login to ArgoCD
argocd login localhost:8080 --insecure

# Add Git repository
argocd repo add https://github.com/your-org/k8s-platform.git

# Create applications
kubectl apply -f kubernetes/argocd/application-set.yaml
```

### Configure Alerting

1. Access Grafana
2. Navigate to Alerting → Notification channels
3. Add Slack/Email/PagerDuty integration
4. Test notifications

### Configure Log Retention

```bash
# Create Elasticsearch ILM policy
kubectl exec -it elasticsearch-0 -n logging -- curl -X PUT "localhost:9200/_ilm/policy/kubernetes-logs" \
  -H 'Content-Type: application/json' -d'
{
  "policy": {
    "phases": {
      "hot": {
        "actions": {
          "rollover": {
            "max_age": "7d",
            "max_size": "50gb"
          }
        }
      },
      "delete": {
        "min_age": "30d",
        "actions": {
          "delete": {}
        }
      }
    }
  }
}'
```

### Enable Auto-scaling

```bash
# Apply HPA to your applications
kubectl apply -f kubernetes/autoscaling/hpa-example.yaml

# Apply VPA
kubectl apply -f kubernetes/autoscaling/vpa-example.yaml
```

## Troubleshooting

### Pods Not Starting

```bash
# Check pod status
kubectl describe pod <pod-name> -n <namespace>

# Check logs
kubectl logs <pod-name> -n <namespace>

# Check events
kubectl get events -n <namespace> --sort-by='.lastTimestamp'
```

### Network Issues

```bash
# Test DNS
kubectl run -it --rm debug --image=busybox --restart=Never -- nslookup kubernetes.default

# Test connectivity
kubectl run -it --rm debug --image=nicolaka/netshoot --restart=Never -- bash
```

### Storage Issues

```bash
# Check PVCs
kubectl get pvc --all-namespaces

# Check PVs
kubectl get pv

# Describe PVC
kubectl describe pvc <pvc-name> -n <namespace>
```

### Istio Issues

```bash
# Check Istio status
istioctl analyze

# Check proxy status
istioctl proxy-status

# Check configuration
istioctl proxy-config cluster <pod-name> -n <namespace>
```

## Rollback Procedures

### Rollback Application

```bash
# Via kubectl
kubectl rollout undo deployment/<deployment-name> -n <namespace>

# Via ArgoCD
argocd app rollback <app-name> <revision>
```

### Rollback Platform Component

```bash
# Via Helm
helm rollback <release-name> <revision> -n <namespace>

# Via kubectl
kubectl rollout undo deployment/<deployment-name> -n <namespace>
```

### Rollback Infrastructure

```bash
cd terraform/environments/dev
terraform plan -target=<resource>
terraform apply -target=<resource>
```

## Cleanup

### Remove Platform Components

```bash
./scripts/cleanup-platform.sh
```

### Destroy Infrastructure

```bash
cd terraform/environments/dev
terraform destroy
```

## Next Steps

1. Review [Operations Runbook](runbook.md)
2. Configure [Monitoring & Alerting](monitoring.md)
3. Implement [Security Best Practices](security.md)
4. Set up [Disaster Recovery](disaster-recovery.md)
