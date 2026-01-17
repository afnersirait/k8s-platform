# Monitoring Guide

## Overview

The platform uses Prometheus for metrics collection, Grafana for visualization, and AlertManager for alert routing. This provides comprehensive observability across infrastructure, platform, and applications.

## Architecture

```
┌─────────────────────────────────────────────────────────┐
│                    Applications                         │
│              (Expose /metrics endpoint)                 │
└────────────────────┬────────────────────────────────────┘
                     │
                     ▼
┌─────────────────────────────────────────────────────────┐
│                   Prometheus                            │
│            (Scrape metrics every 15s)                   │
│              - 30 day retention                         │
│              - 100GB storage                            │
└────────────┬────────────────────┬───────────────────────┘
             │                    │
             ▼                    ▼
┌────────────────────┐   ┌───────────────────────────────┐
│     Grafana        │   │      AlertManager             │
│  (Visualization)   │   │   (Alert Routing)             │
└────────────────────┘   └───────────────────────────────┘
```

## Prometheus

### Metrics Collection

Prometheus automatically discovers and scrapes:
- **Kubernetes API Server**: Cluster metrics
- **Kubelet**: Node and pod metrics
- **cAdvisor**: Container metrics
- **Kube State Metrics**: Kubernetes object state
- **Node Exporter**: Node-level metrics
- **Application Pods**: Custom metrics (via annotations)

### Service Discovery

```yaml
# Automatic pod discovery via annotations
annotations:
  prometheus.io/scrape: "true"
  prometheus.io/port: "9090"
  prometheus.io/path: "/metrics"
```

### Querying Metrics

#### Access Prometheus UI

```bash
kubectl port-forward svc/prometheus-kube-prometheus-prometheus -n monitoring 9090:9090
```

Open: http://localhost:9090

#### Common PromQL Queries

**CPU Usage**
```promql
# Node CPU usage
100 - (avg by (instance) (irate(node_cpu_seconds_total{mode="idle"}[5m])) * 100)

# Pod CPU usage
sum(rate(container_cpu_usage_seconds_total{container!=""}[5m])) by (namespace, pod)

# CPU throttling
rate(container_cpu_cfs_throttled_seconds_total[5m])
```

**Memory Usage**
```promql
# Node memory usage
(1 - (node_memory_MemAvailable_bytes / node_memory_MemTotal_bytes)) * 100

# Pod memory usage
sum(container_memory_working_set_bytes{container!=""}) by (namespace, pod)

# Memory limit usage
sum(container_memory_working_set_bytes{container!=""}) by (pod) / 
sum(container_spec_memory_limit_bytes{container!=""}) by (pod) * 100
```

**Network**
```promql
# Network receive rate
rate(container_network_receive_bytes_total[5m])

# Network transmit rate
rate(container_network_transmit_bytes_total[5m])
```

**Disk**
```promql
# Disk usage
(1 - (node_filesystem_avail_bytes / node_filesystem_size_bytes)) * 100

# Disk I/O
rate(node_disk_read_bytes_total[5m])
rate(node_disk_written_bytes_total[5m])
```

**Kubernetes**
```promql
# Pod count by namespace
count(kube_pod_info) by (namespace)

# Failed pods
kube_pod_status_phase{phase="Failed"}

# Pending pods
kube_pod_status_phase{phase="Pending"}

# Container restarts
rate(kube_pod_container_status_restarts_total[15m])
```

**Istio**
```promql
# Request rate
rate(istio_requests_total[5m])

# Request duration
histogram_quantile(0.99, rate(istio_request_duration_milliseconds_bucket[5m]))

# Error rate
rate(istio_requests_total{response_code=~"5.."}[5m])
```

### Recording Rules

```yaml
# Pre-compute expensive queries
groups:
- name: node_rules
  interval: 30s
  rules:
  - record: instance:node_cpu_utilization:rate5m
    expr: 100 - (avg by (instance) (irate(node_cpu_seconds_total{mode="idle"}[5m])) * 100)
  
  - record: instance:node_memory_utilization:ratio
    expr: 1 - (node_memory_MemAvailable_bytes / node_memory_MemTotal_bytes)
```

## Grafana

### Access Grafana

```bash
kubectl port-forward svc/prometheus-grafana -n monitoring 3000:80
```

Open: http://localhost:3000
- Username: `admin`
- Password: Get from secret

```bash
kubectl get secret -n monitoring prometheus-grafana \
  -o jsonpath="{.data.admin-password}" | base64 -d
```

### Pre-configured Dashboards

1. **Kubernetes Cluster Overview** (ID: 7249)
   - Cluster-wide metrics
   - Node status and resources
   - Pod distribution

2. **Kubernetes Pods** (ID: 6417)
   - Pod CPU/Memory usage
   - Network traffic
   - Container restarts

3. **Node Exporter** (ID: 1860)
   - Detailed node metrics
   - CPU, memory, disk, network
   - System load

4. **Istio Mesh** (ID: 7639)
   - Service mesh overview
   - Request rates and latencies
   - Error rates

5. **Istio Service** (ID: 7636)
   - Per-service metrics
   - Request/response metrics
   - Dependency graph

### Creating Custom Dashboards

#### Example: Application Dashboard

```json
{
  "dashboard": {
    "title": "Application Metrics",
    "panels": [
      {
        "title": "Request Rate",
        "targets": [
          {
            "expr": "rate(http_requests_total{app=\"myapp\"}[5m])"
          }
        ]
      },
      {
        "title": "Response Time (p99)",
        "targets": [
          {
            "expr": "histogram_quantile(0.99, rate(http_request_duration_seconds_bucket{app=\"myapp\"}[5m]))"
          }
        ]
      },
      {
        "title": "Error Rate",
        "targets": [
          {
            "expr": "rate(http_requests_total{app=\"myapp\",status=~\"5..\"}[5m])"
          }
        ]
      }
    ]
  }
}
```

### Dashboard Best Practices

1. **Use variables** for dynamic filtering (namespace, pod, etc.)
2. **Set appropriate time ranges** (last 1h, 6h, 24h)
3. **Use meaningful panel titles** and descriptions
4. **Add thresholds** for visual alerts
5. **Group related metrics** in rows
6. **Use appropriate visualizations** (graph, gauge, stat, table)

## AlertManager

### Alert Configuration

Alerts are defined in PrometheusRule resources:

```yaml
apiVersion: monitoring.coreos.com/v1
kind: PrometheusRule
metadata:
  name: application-alerts
  namespace: monitoring
spec:
  groups:
  - name: application
    interval: 30s
    rules:
    - alert: HighErrorRate
      expr: |
        rate(http_requests_total{status=~"5.."}[5m]) > 0.05
      for: 5m
      labels:
        severity: critical
        team: backend
      annotations:
        summary: "High error rate detected"
        description: "Error rate is {{ $value | humanizePercentage }} for {{ $labels.service }}"
```

### Alert Routing

```yaml
# AlertManager configuration
route:
  receiver: 'default'
  group_by: ['alertname', 'cluster', 'service']
  group_wait: 10s
  group_interval: 10s
  repeat_interval: 12h
  
  routes:
  - match:
      severity: critical
    receiver: pagerduty
    continue: true
  
  - match:
      severity: warning
    receiver: slack
  
  - match:
      team: backend
    receiver: backend-team

receivers:
- name: 'default'
  email_configs:
  - to: 'platform-team@example.com'

- name: 'slack'
  slack_configs:
  - api_url: 'https://hooks.slack.com/services/XXX'
    channel: '#alerts'
    title: '{{ .GroupLabels.alertname }}'
    text: '{{ range .Alerts }}{{ .Annotations.description }}{{ end }}'

- name: 'pagerduty'
  pagerduty_configs:
  - service_key: 'YOUR_SERVICE_KEY'

- name: 'backend-team'
  slack_configs:
  - api_url: 'https://hooks.slack.com/services/XXX'
    channel: '#backend-alerts'
```

### Silence Alerts

```bash
# Via AlertManager UI
kubectl port-forward svc/prometheus-kube-prometheus-alertmanager -n monitoring 9093:9093

# Via amtool
amtool silence add alertname=HighCPU --duration=2h --comment="Planned maintenance"
```

## Application Instrumentation

### Exposing Metrics

#### Go Application

```go
package main

import (
    "net/http"
    "github.com/prometheus/client_golang/prometheus"
    "github.com/prometheus/client_golang/prometheus/promhttp"
)

var (
    httpRequestsTotal = prometheus.NewCounterVec(
        prometheus.CounterOpts{
            Name: "http_requests_total",
            Help: "Total number of HTTP requests",
        },
        []string{"method", "endpoint", "status"},
    )
    
    httpRequestDuration = prometheus.NewHistogramVec(
        prometheus.HistogramOpts{
            Name: "http_request_duration_seconds",
            Help: "HTTP request duration in seconds",
            Buckets: prometheus.DefBuckets,
        },
        []string{"method", "endpoint"},
    )
)

func init() {
    prometheus.MustRegister(httpRequestsTotal)
    prometheus.MustRegister(httpRequestDuration)
}

func main() {
    http.Handle("/metrics", promhttp.Handler())
    http.ListenAndServe(":9090", nil)
}
```

#### Python Application

```python
from prometheus_client import Counter, Histogram, start_http_server

# Define metrics
http_requests_total = Counter(
    'http_requests_total',
    'Total HTTP requests',
    ['method', 'endpoint', 'status']
)

http_request_duration = Histogram(
    'http_request_duration_seconds',
    'HTTP request duration',
    ['method', 'endpoint']
)

# Start metrics server
start_http_server(9090)

# Instrument your code
@http_request_duration.time()
def handle_request():
    # Your code here
    http_requests_total.labels(method='GET', endpoint='/api', status='200').inc()
```

### Kubernetes Deployment with Metrics

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: myapp
spec:
  template:
    metadata:
      annotations:
        prometheus.io/scrape: "true"
        prometheus.io/port: "9090"
        prometheus.io/path: "/metrics"
    spec:
      containers:
      - name: myapp
        image: myapp:1.0
        ports:
        - containerPort: 8080
          name: http
        - containerPort: 9090
          name: metrics
```

## Service Monitors

For more control over scraping, use ServiceMonitor:

```yaml
apiVersion: monitoring.coreos.com/v1
kind: ServiceMonitor
metadata:
  name: myapp-monitor
  namespace: monitoring
spec:
  selector:
    matchLabels:
      app: myapp
  namespaceSelector:
    matchNames:
    - applications
  endpoints:
  - port: metrics
    interval: 30s
    path: /metrics
```

## Distributed Tracing (Jaeger)

### Access Jaeger UI

```bash
kubectl port-forward svc/jaeger-query -n istio-system 16686:16686
```

Open: http://localhost:16686

### Trace Analysis

1. **Select service** from dropdown
2. **Set time range** (last 1h, 6h, etc.)
3. **Filter by tags** (http.status_code, error, etc.)
4. **View trace details** to see request flow
5. **Identify bottlenecks** by examining span durations

### Instrumentation

Istio automatically generates traces. For custom spans:

```go
import "go.opentelemetry.io/otel"

tracer := otel.Tracer("myapp")
ctx, span := tracer.Start(ctx, "operation-name")
defer span.End()

// Your code here
span.SetAttributes(attribute.String("key", "value"))
```

## Monitoring Best Practices

### 1. Golden Signals

Monitor these four key metrics:
- **Latency**: Request duration
- **Traffic**: Request rate
- **Errors**: Error rate
- **Saturation**: Resource utilization

### 2. Alert Fatigue Prevention

- Set appropriate thresholds
- Use `for` clause to avoid flapping
- Group related alerts
- Use severity levels correctly
- Regular alert review and tuning

### 3. Dashboard Organization

- Create role-specific dashboards (SRE, Dev, Business)
- Use consistent naming conventions
- Add documentation links
- Include runbook links in alerts

### 4. Retention Policies

- **Prometheus**: 30 days (configurable)
- **Logs**: 30 days in Elasticsearch
- **Traces**: 7 days in Jaeger
- **Long-term storage**: Use Thanos or Cortex

### 5. Performance Optimization

- Use recording rules for expensive queries
- Limit cardinality of labels
- Set appropriate scrape intervals
- Use relabeling to drop unnecessary metrics

## Troubleshooting Monitoring

### Prometheus Not Scraping

```bash
# Check Prometheus targets
kubectl port-forward svc/prometheus-kube-prometheus-prometheus -n monitoring 9090:9090
# Visit http://localhost:9090/targets

# Check service monitor
kubectl get servicemonitor -n monitoring

# Check pod annotations
kubectl get pod <pod-name> -n <namespace> -o yaml | grep prometheus
```

### Grafana Dashboard Empty

```bash
# Check datasource
# Grafana UI → Configuration → Data Sources

# Test Prometheus connectivity
kubectl exec -it <grafana-pod> -n monitoring -- \
  wget -O- http://prometheus-kube-prometheus-prometheus:9090/api/v1/query?query=up

# Check dashboard JSON for errors
```

### Alerts Not Firing

```bash
# Check alert rules
kubectl get prometheusrules -n monitoring

# Check AlertManager
kubectl port-forward svc/prometheus-kube-prometheus-alertmanager -n monitoring 9093:9093

# Check alert state in Prometheus
# Prometheus UI → Alerts
```

## Monitoring Checklist

- [ ] Prometheus scraping all targets
- [ ] Grafana dashboards configured
- [ ] Alerts defined and tested
- [ ] AlertManager routing configured
- [ ] Application metrics exposed
- [ ] Service monitors created
- [ ] Retention policies set
- [ ] Backup strategy in place
- [ ] Documentation updated
- [ ] Team trained on tools

## References

- [Prometheus Documentation](https://prometheus.io/docs/)
- [Grafana Documentation](https://grafana.com/docs/)
- [PromQL Cheat Sheet](https://promlabs.com/promql-cheat-sheet/)
- [Istio Observability](https://istio.io/latest/docs/tasks/observability/)
