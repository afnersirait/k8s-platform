# Operations Runbook

## Daily Operations

### Health Checks

```bash
# Check cluster health
kubectl get nodes
kubectl get componentstatuses

# Check critical pods
kubectl get pods -n kube-system
kubectl get pods -n istio-system
kubectl get pods -n monitoring
kubectl get pods -n logging
kubectl get pods -n argocd

# Check pod resource usage
kubectl top nodes
kubectl top pods --all-namespaces
```

### Monitoring Dashboards

Daily review these Grafana dashboards:
- Kubernetes Cluster Overview
- Node Metrics
- Pod Metrics
- Istio Service Mesh
- Application Performance

## Common Operational Tasks

### Scaling Applications

#### Manual Scaling

```bash
# Scale deployment
kubectl scale deployment <name> --replicas=5 -n <namespace>

# Verify
kubectl get deployment <name> -n <namespace>
```

#### Auto-scaling Configuration

```bash
# Create HPA
kubectl autoscale deployment <name> \
  --cpu-percent=70 \
  --min=2 \
  --max=10 \
  -n <namespace>

# Check HPA status
kubectl get hpa -n <namespace>
```

### Managing Secrets

#### Using Sealed Secrets

```bash
# Install kubeseal CLI
brew install kubeseal

# Create sealed secret
kubectl create secret generic my-secret \
  --from-literal=password=mypassword \
  --dry-run=client -o yaml | \
  kubeseal -o yaml > sealed-secret.yaml

# Apply sealed secret
kubectl apply -f sealed-secret.yaml
```

#### Rotating Secrets

```bash
# Update secret
kubectl create secret generic my-secret \
  --from-literal=password=newpassword \
  --dry-run=client -o yaml | \
  kubectl apply -f -

# Restart pods to pick up new secret
kubectl rollout restart deployment/<name> -n <namespace>
```

### Certificate Management

```bash
# Check certificate expiration
kubectl get certificates --all-namespaces

# Renew certificate (cert-manager)
kubectl delete certificate <cert-name> -n <namespace>
# cert-manager will automatically recreate it
```

### Log Management

#### Viewing Logs

```bash
# Pod logs
kubectl logs <pod-name> -n <namespace>

# Follow logs
kubectl logs -f <pod-name> -n <namespace>

# Previous container logs
kubectl logs <pod-name> -n <namespace> --previous

# Multi-container pod
kubectl logs <pod-name> -c <container-name> -n <namespace>
```

#### Kibana Queries

Common Kibana search queries:
- Error logs: `level:error`
- Specific namespace: `kubernetes.namespace_name:"applications"`
- Time range: Last 15 minutes
- Specific pod: `kubernetes.pod_name:"my-pod"`

### Backup Operations

#### Backup Persistent Volumes

```bash
# Create snapshot (AWS EBS)
aws ec2 create-snapshot \
  --volume-id <volume-id> \
  --description "Backup $(date +%Y-%m-%d)"

# List snapshots
aws ec2 describe-snapshots --owner-ids self
```

#### Backup Elasticsearch

```bash
# Create snapshot repository
kubectl exec -it elasticsearch-0 -n logging -- curl -X PUT "localhost:9200/_snapshot/backup" \
  -H 'Content-Type: application/json' -d'
{
  "type": "fs",
  "settings": {
    "location": "/usr/share/elasticsearch/backup"
  }
}'

# Create snapshot
kubectl exec -it elasticsearch-0 -n logging -- curl -X PUT "localhost:9200/_snapshot/backup/snapshot_$(date +%Y%m%d)" \
  -H 'Content-Type: application/json' -d'
{
  "indices": "kubernetes-*",
  "ignore_unavailable": true,
  "include_global_state": false
}'
```

#### Backup Prometheus

```bash
# Prometheus data is stored in PVC
# Create PVC snapshot or use Velero for backup
```

### Updating Platform Components

#### Update Istio

```bash
# Download new version
curl -L https://istio.io/downloadIstio | ISTIO_VERSION=1.21.0 sh -

# Upgrade
istioctl upgrade -f kubernetes/service-mesh/istio/istio-operator.yaml

# Verify
istioctl version
```

#### Update Monitoring Stack

```bash
# Update Helm chart
helm repo update

# Upgrade release
helm upgrade prometheus prometheus-community/kube-prometheus-stack \
  -n monitoring \
  --values kubernetes/monitoring/prometheus/values.yaml

# Verify
kubectl rollout status deployment/prometheus-kube-prometheus-operator -n monitoring
```

#### Update ArgoCD

```bash
# Update to latest stable
kubectl apply -n argocd -f https://raw.githubusercontent.com/argoproj/argo-cd/stable/manifests/install.yaml

# Verify
kubectl rollout status deployment/argocd-server -n argocd
```

## Incident Response

### High CPU Usage

```bash
# Identify high CPU pods
kubectl top pods --all-namespaces | sort -k3 -rn | head -10

# Check HPA status
kubectl get hpa --all-namespaces

# Scale if needed
kubectl scale deployment <name> --replicas=<count> -n <namespace>

# Check for CPU throttling
kubectl describe pod <pod-name> -n <namespace> | grep -i throttl
```

### High Memory Usage

```bash
# Identify high memory pods
kubectl top pods --all-namespaces | sort -k4 -rn | head -10

# Check for OOMKilled pods
kubectl get pods --all-namespaces | grep OOMKilled

# Check memory limits
kubectl describe pod <pod-name> -n <namespace> | grep -i memory

# Increase memory limits if needed
kubectl set resources deployment <name> \
  --limits=memory=2Gi \
  --requests=memory=1Gi \
  -n <namespace>
```

### Pod Crash Loop

```bash
# Check pod status
kubectl get pod <pod-name> -n <namespace>

# Check events
kubectl describe pod <pod-name> -n <namespace>

# Check logs
kubectl logs <pod-name> -n <namespace> --previous

# Common fixes:
# 1. Check resource limits
# 2. Verify configuration
# 3. Check dependencies
# 4. Review recent changes
```

### Node Not Ready

```bash
# Check node status
kubectl describe node <node-name>

# Check node conditions
kubectl get node <node-name> -o yaml | grep -A 10 conditions

# Drain node
kubectl drain <node-name> --ignore-daemonsets --delete-emptydir-data

# Cordon node (prevent scheduling)
kubectl cordon <node-name>

# Uncordon when fixed
kubectl uncordon <node-name>
```

### Service Unavailable

```bash
# Check service endpoints
kubectl get endpoints <service-name> -n <namespace>

# Check pod selectors
kubectl get service <service-name> -n <namespace> -o yaml | grep selector

# Check matching pods
kubectl get pods -l <selector> -n <namespace>

# Check Istio virtual service
kubectl get virtualservice -n <namespace>
kubectl describe virtualservice <name> -n <namespace>
```

### Persistent Volume Issues

```bash
# Check PVC status
kubectl get pvc -n <namespace>

# Check PV status
kubectl get pv

# Describe PVC
kubectl describe pvc <pvc-name> -n <namespace>

# Check storage class
kubectl get storageclass

# Force delete stuck PVC (caution!)
kubectl patch pvc <pvc-name> -n <namespace> -p '{"metadata":{"finalizers":null}}'
```

### Network Connectivity Issues

```bash
# Test DNS resolution
kubectl run -it --rm debug --image=busybox --restart=Never -- nslookup kubernetes.default

# Test service connectivity
kubectl run -it --rm debug --image=nicolaka/netshoot --restart=Never -- bash
# Inside container:
curl http://<service-name>.<namespace>.svc.cluster.local

# Check network policies
kubectl get networkpolicies -n <namespace>

# Check Istio sidecar injection
kubectl get pod <pod-name> -n <namespace> -o jsonpath='{.spec.containers[*].name}'
```

### Elasticsearch Issues

```bash
# Check cluster health
kubectl exec -it elasticsearch-0 -n logging -- curl localhost:9200/_cluster/health?pretty

# Check node status
kubectl exec -it elasticsearch-0 -n logging -- curl localhost:9200/_cat/nodes?v

# Check indices
kubectl exec -it elasticsearch-0 -n logging -- curl localhost:9200/_cat/indices?v

# Delete old indices
kubectl exec -it elasticsearch-0 -n logging -- curl -X DELETE localhost:9200/kubernetes-2024.01.01
```

### Prometheus Issues

```bash
# Check Prometheus targets
kubectl port-forward svc/prometheus-kube-prometheus-prometheus -n monitoring 9090:9090
# Open http://localhost:9090/targets

# Check Prometheus config
kubectl get configmap prometheus-kube-prometheus-prometheus-rulefiles-0 -n monitoring -o yaml

# Reload Prometheus config
kubectl exec -it prometheus-kube-prometheus-prometheus-0 -n monitoring -- curl -X POST http://localhost:9090/-/reload
```

## Performance Tuning

### Optimize Resource Requests/Limits

```bash
# Use VPA recommendations
kubectl get vpa -n <namespace>
kubectl describe vpa <vpa-name> -n <namespace>

# Apply recommendations
kubectl set resources deployment <name> \
  --requests=cpu=100m,memory=256Mi \
  --limits=cpu=500m,memory=512Mi \
  -n <namespace>
```

### Optimize HPA Settings

```bash
# Edit HPA
kubectl edit hpa <hpa-name> -n <namespace>

# Recommended settings:
# - scaleDown.stabilizationWindowSeconds: 300
# - scaleUp.stabilizationWindowSeconds: 0
# - CPU target: 70%
# - Memory target: 80%
```

### Optimize Istio Performance

```bash
# Reduce proxy resource usage
kubectl edit configmap istio -n istio-system

# Set concurrency
# proxy.concurrency: 2

# Restart pods to apply
kubectl rollout restart deployment -n <namespace>
```

## Maintenance Windows

### Planned Maintenance Checklist

1. **Pre-maintenance**:
   - Notify stakeholders
   - Create backups
   - Review change plan
   - Prepare rollback plan

2. **During maintenance**:
   - Drain nodes if needed
   - Apply updates
   - Monitor health
   - Test functionality

3. **Post-maintenance**:
   - Verify all services
   - Check monitoring
   - Review logs
   - Update documentation

### Node Maintenance

```bash
# Drain node
kubectl drain <node-name> --ignore-daemonsets --delete-emptydir-data

# Perform maintenance (OS updates, etc.)

# Uncordon node
kubectl uncordon <node-name>

# Verify pods rescheduled
kubectl get pods -o wide --all-namespaces | grep <node-name>
```

## Monitoring & Alerts

### Critical Alerts

- **Node Not Ready**: Immediate action required
- **Pod Crash Loop**: Investigate within 15 minutes
- **High CPU/Memory**: Scale or optimize within 30 minutes
- **Disk Space Critical**: Free up space within 1 hour
- **Certificate Expiring**: Renew within 7 days

### Alert Response

1. Acknowledge alert
2. Assess severity
3. Follow runbook procedures
4. Escalate if needed
5. Document resolution
6. Post-mortem if major incident

## Useful Commands Reference

```bash
# Get all resources in namespace
kubectl get all -n <namespace>

# Get resource YAML
kubectl get <resource> <name> -n <namespace> -o yaml

# Edit resource
kubectl edit <resource> <name> -n <namespace>

# Delete resource
kubectl delete <resource> <name> -n <namespace>

# Execute command in pod
kubectl exec -it <pod-name> -n <namespace> -- /bin/bash

# Copy files to/from pod
kubectl cp <pod-name>:/path/to/file ./local-file -n <namespace>
kubectl cp ./local-file <pod-name>:/path/to/file -n <namespace>

# Port forward
kubectl port-forward <pod-name> <local-port>:<pod-port> -n <namespace>

# Get events
kubectl get events -n <namespace> --sort-by='.lastTimestamp'

# Watch resources
kubectl get pods -n <namespace> -w
```

## Contact & Escalation

- **Platform Team**: platform-team@company.com
- **On-call**: Use PagerDuty
- **Slack**: #platform-ops
- **Documentation**: https://docs.company.com/k8s-platform
