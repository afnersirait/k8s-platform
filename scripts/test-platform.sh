#!/bin/bash

set -e

echo "================================================"
echo "Testing Kubernetes Platform"
echo "================================================"

test_cluster_connectivity() {
    echo ""
    echo "Test 1: Cluster Connectivity"
    echo "----------------------------"
    
    if kubectl cluster-info &> /dev/null; then
        echo "✓ Cluster is accessible"
    else
        echo "✗ Cannot connect to cluster"
        exit 1
    fi
}

test_core_components() {
    echo ""
    echo "Test 2: Core Components"
    echo "-----------------------"
    
    namespaces=("monitoring" "logging" "argocd" "istio-system" "applications")
    
    for ns in "${namespaces[@]}"; do
        if kubectl get namespace "$ns" &> /dev/null; then
            echo "✓ Namespace $ns exists"
        else
            echo "✗ Namespace $ns not found"
            exit 1
        fi
    done
}

test_monitoring() {
    echo ""
    echo "Test 3: Monitoring Stack"
    echo "------------------------"
    
    if kubectl get deployment prometheus-kube-prometheus-operator -n monitoring &> /dev/null; then
        echo "✓ Prometheus Operator deployed"
    else
        echo "✗ Prometheus Operator not found"
        exit 1
    fi
    
    if kubectl get deployment prometheus-grafana -n monitoring &> /dev/null; then
        echo "✓ Grafana deployed"
    else
        echo "✗ Grafana not found"
        exit 1
    fi
}

test_logging() {
    echo ""
    echo "Test 4: Logging Stack"
    echo "---------------------"
    
    if kubectl get statefulset elasticsearch -n logging &> /dev/null; then
        echo "✓ Elasticsearch deployed"
    else
        echo "✗ Elasticsearch not found"
        exit 1
    fi
    
    if kubectl get deployment kibana -n logging &> /dev/null; then
        echo "✓ Kibana deployed"
    else
        echo "✗ Kibana not found"
        exit 1
    fi
    
    if kubectl get daemonset fluentd -n logging &> /dev/null; then
        echo "✓ Fluentd deployed"
    else
        echo "✗ Fluentd not found"
        exit 1
    fi
}

test_service_mesh() {
    echo ""
    echo "Test 5: Service Mesh (Istio)"
    echo "----------------------------"
    
    if kubectl get deployment istiod -n istio-system &> /dev/null; then
        echo "✓ Istiod deployed"
    else
        echo "✗ Istiod not found"
        exit 1
    fi
    
    if kubectl get deployment istio-ingressgateway -n istio-ingress &> /dev/null; then
        echo "✓ Istio Ingress Gateway deployed"
    else
        echo "✗ Istio Ingress Gateway not found"
        exit 1
    fi
}

test_argocd() {
    echo ""
    echo "Test 6: ArgoCD"
    echo "--------------"
    
    if kubectl get deployment argocd-server -n argocd &> /dev/null; then
        echo "✓ ArgoCD Server deployed"
    else
        echo "✗ ArgoCD Server not found"
        exit 1
    fi
}

test_autoscaling() {
    echo ""
    echo "Test 7: Auto-scaling Components"
    echo "--------------------------------"
    
    if kubectl get deployment metrics-server -n kube-system &> /dev/null; then
        echo "✓ Metrics Server deployed"
    else
        echo "✗ Metrics Server not found"
        exit 1
    fi
    
    if kubectl get deployment cluster-autoscaler -n kube-system &> /dev/null; then
        echo "✓ Cluster Autoscaler deployed"
    else
        echo "✗ Cluster Autoscaler not found"
        exit 1
    fi
}

test_pod_health() {
    echo ""
    echo "Test 8: Pod Health Status"
    echo "-------------------------"
    
    failed_pods=$(kubectl get pods --all-namespaces --field-selector=status.phase!=Running,status.phase!=Succeeded -o json | jq -r '.items | length')
    
    if [ "$failed_pods" -eq 0 ]; then
        echo "✓ All pods are healthy"
    else
        echo "⚠ $failed_pods pods are not in Running/Succeeded state"
        kubectl get pods --all-namespaces --field-selector=status.phase!=Running,status.phase!=Succeeded
    fi
}

test_metrics_api() {
    echo ""
    echo "Test 9: Metrics API"
    echo "-------------------"
    
    if kubectl top nodes &> /dev/null; then
        echo "✓ Metrics API is working"
    else
        echo "✗ Metrics API not available"
        exit 1
    fi
}

test_network_policies() {
    echo ""
    echo "Test 10: Network Policies"
    echo "-------------------------"
    
    policies=$(kubectl get networkpolicies --all-namespaces -o json | jq -r '.items | length')
    
    if [ "$policies" -gt 0 ]; then
        echo "✓ Network policies configured ($policies policies found)"
    else
        echo "⚠ No network policies found"
    fi
}

print_summary() {
    echo ""
    echo "================================================"
    echo "Platform Test Summary"
    echo "================================================"
    echo "All critical tests passed!"
    echo ""
    echo "Platform Status:"
    kubectl get nodes
    echo ""
    kubectl get pods --all-namespaces | grep -E "monitoring|logging|argocd|istio-system" | head -20
    echo ""
    echo "For detailed status, run:"
    echo "  kubectl get all --all-namespaces"
    echo "================================================"
}

main() {
    test_cluster_connectivity
    test_core_components
    test_monitoring
    test_logging
    test_service_mesh
    test_argocd
    test_autoscaling
    test_pod_health
    test_metrics_api
    test_network_policies
    print_summary
}

main "$@"
