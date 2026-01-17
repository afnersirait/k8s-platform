# Troubleshooting Guide

## General Debugging Approach

1. **Identify the problem**: What is not working?
2. **Gather information**: Logs, events, metrics
3. **Form hypothesis**: What could be causing it?
4. **Test hypothesis**: Try fixes
5. **Verify solution**: Confirm it works
6. **Document**: Record the issue and solution

## Common Issues

### 1. Pods Not Starting

#### Symptoms
- Pod stuck in `Pending`, `ContainerCreating`, or `CrashLoopBackOff`

#### Diagnosis

```bash
# Check pod status
kubectl get pod <pod-name> -n <namespace>

# Get detailed information
kubectl describe pod <pod-name> -n <namespace>

# Check events
kubectl get events -n <namespace> --sort-by='.lastTimestamp' | grep <pod-name>
```

#### Common Causes & Solutions

**Insufficient Resources**
```bash
# Check node resources
kubectl top nodes

# Check pod resource requests
kubectl describe pod <pod-name> -n <namespace> | grep -A 5 Requests

# Solution: Scale cluster or reduce resource requests
```

**Image Pull Errors**
```bash
# Check image pull status
kubectl describe pod <pod-name> -n <namespace> | grep -A 10 Events

# Common issues:
# - Wrong image name/tag
# - Missing image pull secrets
# - Private registry authentication

# Solution: Fix image reference or add pull secret
kubectl create secret docker-registry regcred \
  --docker-server=<registry> \
  --docker-username=<username> \
  --docker-password=<password>
```

**Failed Liveness/Readiness Probes**
```bash
# Check probe configuration
kubectl describe pod <pod-name> -n <namespace> | grep -A 10 Liveness
kubectl describe pod <pod-name> -n <namespace> | grep -A 10 Readiness

# Check logs for application errors
kubectl logs <pod-name> -n <namespace>

# Solution: Fix application or adjust probe settings
```

**Volume Mount Issues**
```bash
# Check PVC status
kubectl get pvc -n <namespace>

# Check PV availability
kubectl get pv

# Solution: Ensure PVC is bound and PV exists
```

### 2. Service Not Accessible

#### Symptoms
- Cannot reach service from inside or outside cluster
- Connection timeouts or refused

#### Diagnosis

```bash
# Check service
kubectl get svc <service-name> -n <namespace>

# Check endpoints
kubectl get endpoints <service-name> -n <namespace>

# Describe service
kubectl describe svc <service-name> -n <namespace>
```

#### Solutions

**No Endpoints**
```bash
# Check if pods match service selector
kubectl get pods -l <selector> -n <namespace>

# Verify pod labels
kubectl get pod <pod-name> -n <namespace> --show-labels

# Solution: Fix pod labels or service selector
```

**Network Policy Blocking**
```bash
# Check network policies
kubectl get networkpolicies -n <namespace>

# Describe policy
kubectl describe networkpolicy <policy-name> -n <namespace>

# Solution: Update network policy to allow traffic
```

**Istio Sidecar Issues**
```bash
# Check if sidecar is injected
kubectl get pod <pod-name> -n <namespace> -o jsonpath='{.spec.containers[*].name}'

# Check Istio configuration
istioctl analyze -n <namespace>

# Solution: Enable istio-injection label on namespace
kubectl label namespace <namespace> istio-injection=enabled
```

### 3. High Resource Usage

#### CPU Throttling

```bash
# Check CPU usage
kubectl top pods -n <namespace>

# Check for throttling
kubectl describe pod <pod-name> -n <namespace> | grep -i throttl

# Check limits
kubectl get pod <pod-name> -n <namespace> -o yaml | grep -A 5 limits

# Solution: Increase CPU limits or optimize application
kubectl set resources deployment <name> --limits=cpu=2000m -n <namespace>
```

#### Memory Issues

```bash
# Check memory usage
kubectl top pods -n <namespace>

# Check for OOMKilled
kubectl get pods -n <namespace> | grep OOMKilled

# Check memory limits
kubectl describe pod <pod-name> -n <namespace> | grep -i memory

# Solution: Increase memory limits
kubectl set resources deployment <name> --limits=memory=2Gi -n <namespace>
```

### 4. Persistent Volume Issues

#### PVC Stuck in Pending

```bash
# Check PVC status
kubectl describe pvc <pvc-name> -n <namespace>

# Check storage class
kubectl get storageclass

# Check available PVs
kubectl get pv

# Common issues:
# - No storage class
# - No available PVs
# - Insufficient capacity

# Solution: Create storage class or provision PV
```

#### PVC Won't Delete

```bash
# Check if PVC is in use
kubectl describe pvc <pvc-name> -n <namespace> | grep "Used By"

# Force delete (caution!)
kubectl patch pvc <pvc-name> -n <namespace> -p '{"metadata":{"finalizers":null}}'
kubectl delete pvc <pvc-name> -n <namespace> --force --grace-period=0
```

### 5. Istio Issues

#### Sidecar Not Injected

```bash
# Check namespace label
kubectl get namespace <namespace> --show-labels

# Add injection label
kubectl label namespace <namespace> istio-injection=enabled

# Restart pods
kubectl rollout restart deployment -n <namespace>
```

#### mTLS Issues

```bash
# Check peer authentication
kubectl get peerauthentication -n <namespace>

# Check destination rules
kubectl get destinationrule -n <namespace>

# Verify mTLS status
istioctl authn tls-check <pod-name>.<namespace>

# Solution: Ensure consistent mTLS configuration
```

#### Traffic Not Routing

```bash
# Check virtual services
kubectl get virtualservice -n <namespace>

# Analyze configuration
istioctl analyze -n <namespace>

# Check proxy configuration
istioctl proxy-config route <pod-name> -n <namespace>

# Solution: Fix virtual service or destination rule
```

### 6. Monitoring Issues

#### Prometheus Not Scraping

```bash
# Check Prometheus targets
kubectl port-forward svc/prometheus-kube-prometheus-prometheus -n monitoring 9090:9090
# Visit http://localhost:9090/targets

# Check service monitor
kubectl get servicemonitor -n monitoring

# Check pod annotations
kubectl get pod <pod-name> -n <namespace> -o yaml | grep prometheus

# Solution: Add correct annotations or service monitor
```

#### Grafana Dashboard Empty

```bash
# Check Grafana datasource
kubectl port-forward svc/prometheus-grafana -n monitoring 3000:80
# Visit http://localhost:3000 → Configuration → Data Sources

# Check Prometheus connectivity
kubectl exec -it <grafana-pod> -n monitoring -- wget -O- http://prometheus-kube-prometheus-prometheus:9090/api/v1/query?query=up

# Solution: Fix datasource configuration
```

### 7. Logging Issues

#### Logs Not Appearing in Kibana

```bash
# Check Fluentd pods
kubectl get pods -n logging -l app=fluentd

# Check Fluentd logs
kubectl logs <fluentd-pod> -n logging

# Check Elasticsearch health
kubectl exec -it elasticsearch-0 -n logging -- curl localhost:9200/_cluster/health?pretty

# Check indices
kubectl exec -it elasticsearch-0 -n logging -- curl localhost:9200/_cat/indices?v

# Solution: Fix Fluentd configuration or Elasticsearch connectivity
```

#### Elasticsearch Cluster Red

```bash
# Check cluster health
kubectl exec -it elasticsearch-0 -n logging -- curl localhost:9200/_cluster/health?pretty

# Check shard allocation
kubectl exec -it elasticsearch-0 -n logging -- curl localhost:9200/_cat/shards?v

# Reallocate shards
kubectl exec -it elasticsearch-0 -n logging -- curl -X POST localhost:9200/_cluster/reroute?retry_failed=true

# Solution: Fix node issues or increase replicas
```

### 8. ArgoCD Issues

#### Application Out of Sync

```bash
# Check application status
argocd app get <app-name>

# Check sync status
kubectl get application <app-name> -n argocd -o yaml

# Manual sync
argocd app sync <app-name>

# Solution: Fix Git repository or application manifest
```

#### Application Health Degraded

```bash
# Check application health
argocd app get <app-name>

# Check resource status
kubectl get <resource> -n <namespace>

# Solution: Fix underlying resource issues
```

### 9. Auto-scaling Issues

#### HPA Not Scaling

```bash
# Check HPA status
kubectl get hpa -n <namespace>

# Describe HPA
kubectl describe hpa <hpa-name> -n <namespace>

# Check metrics server
kubectl top pods -n <namespace>

# Common issues:
# - Metrics server not running
# - No resource requests set
# - Metrics not available

# Solution: Deploy metrics server or set resource requests
```

#### Cluster Autoscaler Not Scaling

```bash
# Check cluster autoscaler logs
kubectl logs -n kube-system -l app=cluster-autoscaler

# Check node group tags
# Ensure tags: k8s.io/cluster-autoscaler/enabled and k8s.io/cluster-autoscaler/<cluster-name>

# Check for unschedulable pods
kubectl get pods --all-namespaces --field-selector=status.phase=Pending

# Solution: Fix node group configuration or pod resource requests
```

### 10. Certificate Issues

#### Certificate Expired

```bash
# Check certificate expiration
kubectl get certificates --all-namespaces

# Describe certificate
kubectl describe certificate <cert-name> -n <namespace>

# Force renewal
kubectl delete certificate <cert-name> -n <namespace>
# cert-manager will recreate it

# Solution: Ensure cert-manager is working
```

## Debugging Tools

### Debug Container

```bash
# Run debug container
kubectl run -it --rm debug --image=nicolaka/netshoot --restart=Never -- bash

# Inside container, test:
# - DNS: nslookup kubernetes.default
# - Connectivity: curl http://service.namespace.svc.cluster.local
# - Network: ping, traceroute, netstat
```

### Ephemeral Debug Container

```bash
# Attach debug container to running pod
kubectl debug <pod-name> -n <namespace> -it --image=busybox --target=<container-name>
```

### Port Forwarding

```bash
# Forward pod port
kubectl port-forward <pod-name> <local-port>:<pod-port> -n <namespace>

# Forward service port
kubectl port-forward svc/<service-name> <local-port>:<service-port> -n <namespace>
```

### Logs Analysis

```bash
# Follow logs
kubectl logs -f <pod-name> -n <namespace>

# Previous container logs
kubectl logs <pod-name> -n <namespace> --previous

# All containers in pod
kubectl logs <pod-name> -n <namespace> --all-containers=true

# Specific container
kubectl logs <pod-name> -c <container-name> -n <namespace>

# Tail last N lines
kubectl logs <pod-name> -n <namespace> --tail=100
```

### Resource Inspection

```bash
# Get resource YAML
kubectl get <resource> <name> -n <namespace> -o yaml

# Get resource JSON
kubectl get <resource> <name> -n <namespace> -o json

# Get specific field
kubectl get <resource> <name> -n <namespace> -o jsonpath='{.spec.field}'

# Watch resources
kubectl get <resource> -n <namespace> -w
```

## Performance Debugging

### Slow Application Response

1. **Check resource limits**
   ```bash
   kubectl top pods -n <namespace>
   kubectl describe pod <pod-name> -n <namespace> | grep -A 5 Limits
   ```

2. **Check network latency**
   ```bash
   # Use Jaeger for distributed tracing
   kubectl port-forward svc/jaeger-query -n istio-system 16686:16686
   ```

3. **Check database connections**
   ```bash
   kubectl logs <pod-name> -n <namespace> | grep -i connection
   ```

4. **Profile application**
   ```bash
   # Enable profiling endpoint
   kubectl port-forward <pod-name> 6060:6060 -n <namespace>
   go tool pprof http://localhost:6060/debug/pprof/profile
   ```

## Getting Help

### Collect Diagnostic Information

```bash
# Create diagnostic bundle
kubectl cluster-info dump --output-directory=/tmp/cluster-dump

# Collect logs
kubectl logs <pod-name> -n <namespace> > pod.log

# Collect events
kubectl get events -n <namespace> --sort-by='.lastTimestamp' > events.log

# Collect resource definitions
kubectl get all -n <namespace> -o yaml > resources.yaml
```

### Support Channels

- **Documentation**: Check docs/ directory
- **GitHub Issues**: Report bugs
- **Slack**: #platform-ops
- **Email**: platform-team@company.com

### Useful Links

- [Kubernetes Troubleshooting](https://kubernetes.io/docs/tasks/debug/)
- [Istio Debugging](https://istio.io/latest/docs/ops/diagnostic-tools/)
- [Prometheus Troubleshooting](https://prometheus.io/docs/prometheus/latest/troubleshooting/)
