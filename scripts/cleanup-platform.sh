#!/bin/bash

set -e

echo "================================================"
echo "Cleaning Up Kubernetes Platform"
echo "================================================"
echo ""
echo "WARNING: This will delete all platform components!"
echo "Press Ctrl+C to cancel, or wait 10 seconds to continue..."
sleep 10

echo ""
echo "Starting cleanup..."

echo "Deleting demo applications..."
kubectl delete namespace demo --ignore-not-found=true

echo "Deleting ArgoCD..."
kubectl delete namespace argocd --ignore-not-found=true

echo "Deleting logging stack..."
kubectl delete namespace logging --ignore-not-found=true

echo "Deleting monitoring stack..."
helm uninstall prometheus -n monitoring --ignore-not-found || true
kubectl delete namespace monitoring --ignore-not-found=true

echo "Deleting Istio..."
kubectl delete namespace istio-system --ignore-not-found=true
kubectl delete namespace istio-ingress --ignore-not-found=true

echo "Deleting security components..."
kubectl delete namespace sealed-secrets --ignore-not-found=true

echo "Deleting autoscaling components..."
kubectl delete deployment cluster-autoscaler -n kube-system --ignore-not-found=true
helm uninstall vpa -n kube-system --ignore-not-found || true

echo "Deleting metrics server..."
kubectl delete deployment metrics-server -n kube-system --ignore-not-found=true

echo "Deleting core components..."
kubectl delete namespace applications --ignore-not-found=true

echo ""
echo "================================================"
echo "Cleanup Complete!"
echo "================================================"
echo ""
echo "To completely remove the cluster, run:"
echo "  cd terraform/environments/dev && terraform destroy"
