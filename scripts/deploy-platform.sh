#!/bin/bash

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"
K8S_DIR="$PROJECT_ROOT/kubernetes"

echo "================================================"
echo "Deploying Production-Grade Kubernetes Platform"
echo "================================================"

check_prerequisites() {
    echo "Checking prerequisites..."
    
    command -v kubectl >/dev/null 2>&1 || { echo "kubectl is required but not installed. Aborting." >&2; exit 1; }
    command -v helm >/dev/null 2>&1 || { echo "helm is required but not installed. Aborting." >&2; exit 1; }
    
    kubectl cluster-info >/dev/null 2>&1 || { echo "Cannot connect to Kubernetes cluster. Aborting." >&2; exit 1; }
    
    echo "✓ Prerequisites check passed"
}

deploy_core() {
    echo ""
    echo "Step 1: Deploying Core Components..."
    echo "--------------------------------------"
    
    kubectl apply -f "$K8S_DIR/core/namespaces/namespaces.yaml"
    kubectl apply -f "$K8S_DIR/core/rbac/"
    kubectl apply -f "$K8S_DIR/core/network-policies/"
    
    echo "✓ Core components deployed"
}

deploy_metrics_server() {
    echo ""
    echo "Step 2: Deploying Metrics Server..."
    echo "------------------------------------"
    
    kubectl apply -f "$K8S_DIR/autoscaling/metrics-server.yaml"
    kubectl rollout status deployment/metrics-server -n kube-system --timeout=300s
    
    echo "✓ Metrics Server deployed"
}

deploy_istio() {
    echo ""
    echo "Step 3: Deploying Istio Service Mesh..."
    echo "----------------------------------------"
    
    if ! command -v istioctl &> /dev/null; then
        echo "Installing istioctl..."
        curl -L https://istio.io/downloadIstio | ISTIO_VERSION=1.20.0 sh -
        export PATH=$PWD/istio-1.20.0/bin:$PATH
    fi
    
    istioctl install -f "$K8S_DIR/service-mesh/istio/istio-operator.yaml" -y
    
    kubectl apply -f "$K8S_DIR/service-mesh/istio/peer-authentication.yaml"
    kubectl apply -f "$K8S_DIR/service-mesh/istio/destination-rule.yaml"
    kubectl apply -f "$K8S_DIR/service-mesh/jaeger/deployment.yaml"
    
    kubectl rollout status deployment/istiod -n istio-system --timeout=300s
    
    echo "✓ Istio Service Mesh deployed"
}

deploy_monitoring() {
    echo ""
    echo "Step 4: Deploying Monitoring Stack..."
    echo "--------------------------------------"
    
    helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
    helm repo update
    
    helm upgrade --install prometheus prometheus-community/kube-prometheus-stack \
        --namespace monitoring \
        --create-namespace \
        --values "$K8S_DIR/monitoring/prometheus/values.yaml" \
        --wait \
        --timeout 10m
    
    kubectl apply -f "$K8S_DIR/monitoring/prometheus/alerting-rules.yaml"
    kubectl apply -f "$K8S_DIR/monitoring/prometheus/service-monitor.yaml"
    
    echo "✓ Monitoring stack deployed"
    echo ""
    echo "Grafana credentials:"
    echo "  Username: admin"
    echo "  Password: $(kubectl get secret -n monitoring prometheus-grafana -o jsonpath="{.data.admin-password}" | base64 -d)"
}

deploy_logging() {
    echo ""
    echo "Step 5: Deploying Logging Stack (ELK)..."
    echo "-----------------------------------------"
    
    kubectl apply -f "$K8S_DIR/logging/elasticsearch/statefulset.yaml"
    
    echo "Waiting for Elasticsearch to be ready..."
    kubectl rollout status statefulset/elasticsearch -n logging --timeout=600s
    
    kubectl apply -f "$K8S_DIR/logging/kibana/deployment.yaml"
    kubectl apply -f "$K8S_DIR/logging/fluentd/daemonset.yaml"
    
    kubectl rollout status deployment/kibana -n logging --timeout=300s
    
    echo "✓ Logging stack deployed"
}

deploy_argocd() {
    echo ""
    echo "Step 6: Deploying ArgoCD..."
    echo "---------------------------"
    
    kubectl create namespace argocd --dry-run=client -o yaml | kubectl apply -f -
    
    kubectl apply -n argocd -f https://raw.githubusercontent.com/argoproj/argo-cd/stable/manifests/install.yaml
    
    kubectl apply -f "$K8S_DIR/argocd/install.yaml"
    
    kubectl rollout status deployment/argocd-server -n argocd --timeout=300s
    
    echo "✓ ArgoCD deployed"
    echo ""
    echo "ArgoCD credentials:"
    echo "  Username: admin"
    echo "  Password: $(kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath="{.data.password}" 2>/dev/null | base64 -d || echo "Secret not found yet")"
}

deploy_autoscaling() {
    echo ""
    echo "Step 7: Deploying Auto-scaling Components..."
    echo "---------------------------------------------"
    
    kubectl apply -f "$K8S_DIR/autoscaling/cluster-autoscaler.yaml"
    
    helm repo add fairwinds-stable https://charts.fairwinds.com/stable
    helm repo update
    
    helm upgrade --install vpa fairwinds-stable/vpa \
        --namespace kube-system \
        --wait \
        --timeout 5m
    
    echo "✓ Auto-scaling components deployed"
}

deploy_security() {
    echo ""
    echo "Step 8: Deploying Security Components..."
    echo "-----------------------------------------"
    
    kubectl apply -f "$K8S_DIR/security/pod-security-standards.yaml"
    kubectl apply -f "$K8S_DIR/security/network-policies.yaml"
    kubectl apply -f "$K8S_DIR/security/sealed-secrets.yaml"
    
    echo "✓ Security components deployed"
}

verify_deployment() {
    echo ""
    echo "Step 9: Verifying Deployment..."
    echo "--------------------------------"
    
    echo "Checking pod status in all namespaces..."
    kubectl get pods --all-namespaces | grep -E "monitoring|logging|argocd|istio-system"
    
    echo ""
    echo "Checking services..."
    kubectl get svc -n monitoring
    kubectl get svc -n logging
    kubectl get svc -n argocd
    kubectl get svc -n istio-system
    
    echo "✓ Deployment verification complete"
}

print_access_info() {
    echo ""
    echo "================================================"
    echo "Platform Deployment Complete!"
    echo "================================================"
    echo ""
    echo "Access Platform Services:"
    echo ""
    echo "1. Grafana (Monitoring):"
    echo "   kubectl port-forward svc/prometheus-grafana -n monitoring 3000:80"
    echo "   URL: http://localhost:3000"
    echo "   User: admin"
    echo ""
    echo "2. Kibana (Logging):"
    echo "   kubectl port-forward svc/kibana -n logging 5601:5601"
    echo "   URL: http://localhost:5601"
    echo ""
    echo "3. ArgoCD:"
    echo "   kubectl port-forward svc/argocd-server -n argocd 8080:443"
    echo "   URL: https://localhost:8080"
    echo "   User: admin"
    echo ""
    echo "4. Prometheus:"
    echo "   kubectl port-forward svc/prometheus-kube-prometheus-prometheus -n monitoring 9090:9090"
    echo "   URL: http://localhost:9090"
    echo ""
    echo "5. Jaeger (Tracing):"
    echo "   kubectl port-forward svc/jaeger-query -n istio-system 16686:16686"
    echo "   URL: http://localhost:16686"
    echo ""
    echo "For more information, see docs/ directory"
    echo "================================================"
}

main() {
    check_prerequisites
    deploy_core
    deploy_metrics_server
    deploy_istio
    deploy_monitoring
    deploy_logging
    deploy_argocd
    deploy_autoscaling
    deploy_security
    verify_deployment
    print_access_info
}

main "$@"
