# Security Guide

## Security Principles

This platform implements defense-in-depth security with multiple layers:

1. **Infrastructure Security**: Network isolation, security groups
2. **Cluster Security**: RBAC, Pod Security Standards
3. **Network Security**: Network policies, service mesh mTLS
4. **Application Security**: Container security, secret management
5. **Data Security**: Encryption at rest and in transit

## Infrastructure Security

### Network Isolation

```hcl
# VPC with private/public subnets
# Private subnets: Workloads (no direct internet access)
# Public subnets: Load balancers only
# NAT Gateway: Controlled egress from private subnets
```

### Security Groups

- **Control Plane**: Restricted to authorized IPs
- **Worker Nodes**: Allow only necessary ports
- **Load Balancers**: Public access on 80/443 only

### IAM Best Practices

```bash
# Use IAM roles for service accounts (IRSA)
# Principle of least privilege
# Regular access reviews
# MFA for human access
```

## Kubernetes Security

### RBAC (Role-Based Access Control)

#### Admin Role
```yaml
# Full cluster access
# Use sparingly, audit regularly
```

#### Developer Role
```yaml
# Namespace-scoped access
# Can manage applications
# Cannot modify cluster resources
```

#### Viewer Role
```yaml
# Read-only access
# Useful for monitoring teams
```

#### Creating Custom Roles

```bash
# Create role
kubectl create role developer \
  --verb=get,list,watch,create,update,patch,delete \
  --resource=pods,deployments,services \
  -n applications

# Create role binding
kubectl create rolebinding developer-binding \
  --role=developer \
  --user=john@example.com \
  -n applications
```

### Pod Security Standards

Three levels enforced:
- **Privileged**: Unrestricted (system namespaces only)
- **Baseline**: Minimally restrictive (monitoring, logging)
- **Restricted**: Heavily restricted (application namespaces)

#### Restricted Policy Requirements

```yaml
# Must run as non-root
# No privilege escalation
# Drop all capabilities
# Read-only root filesystem
# Seccomp profile applied
```

#### Example Secure Pod

```yaml
apiVersion: v1
kind: Pod
metadata:
  name: secure-app
spec:
  securityContext:
    runAsNonRoot: true
    runAsUser: 1000
    fsGroup: 1000
    seccompProfile:
      type: RuntimeDefault
  containers:
  - name: app
    image: myapp:1.0
    securityContext:
      allowPrivilegeEscalation: false
      readOnlyRootFilesystem: true
      capabilities:
        drop:
        - ALL
    volumeMounts:
    - name: tmp
      mountPath: /tmp
  volumes:
  - name: tmp
    emptyDir: {}
```

## Network Security

### Network Policies

#### Default Deny All

```yaml
# Deny all ingress and egress by default
# Explicitly allow required traffic
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: default-deny-all
spec:
  podSelector: {}
  policyTypes:
  - Ingress
  - Egress
```

#### Allow Specific Traffic

```yaml
# Allow traffic from specific namespaces/pods
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: allow-frontend-to-backend
spec:
  podSelector:
    matchLabels:
      app: backend
  policyTypes:
  - Ingress
  ingress:
  - from:
    - podSelector:
        matchLabels:
          app: frontend
    ports:
    - protocol: TCP
      port: 8080
```

### Service Mesh Security (Istio)

#### Mutual TLS (mTLS)

```yaml
# Enforce STRICT mTLS for all services
apiVersion: security.istio.io/v1beta1
kind: PeerAuthentication
metadata:
  name: default
  namespace: istio-system
spec:
  mtls:
    mode: STRICT
```

#### Authorization Policies

```yaml
# Allow only specific services to communicate
apiVersion: security.istio.io/v1beta1
kind: AuthorizationPolicy
metadata:
  name: frontend-policy
  namespace: applications
spec:
  selector:
    matchLabels:
      app: backend
  action: ALLOW
  rules:
  - from:
    - source:
        principals: ["cluster.local/ns/applications/sa/frontend"]
    to:
    - operation:
        methods: ["GET", "POST"]
        paths: ["/api/*"]
```

## Secret Management

### Sealed Secrets

```bash
# Install kubeseal
brew install kubeseal

# Create sealed secret
kubectl create secret generic db-credentials \
  --from-literal=username=admin \
  --from-literal=password=secretpass \
  --dry-run=client -o yaml | \
  kubeseal -o yaml > sealed-secret.yaml

# Apply sealed secret
kubectl apply -f sealed-secret.yaml

# The actual secret is automatically created
kubectl get secret db-credentials -n <namespace>
```

### Secret Best Practices

1. **Never commit secrets to Git**
2. **Use sealed secrets or external secret managers**
3. **Rotate secrets regularly**
4. **Limit secret access via RBAC**
5. **Audit secret access**
6. **Use short-lived credentials when possible**

### External Secrets Operator (Optional)

```bash
# Install External Secrets Operator
helm repo add external-secrets https://charts.external-secrets.io
helm install external-secrets external-secrets/external-secrets -n kube-system

# Configure AWS Secrets Manager backend
kubectl apply -f - <<EOF
apiVersion: external-secrets.io/v1beta1
kind: SecretStore
metadata:
  name: aws-secrets-manager
  namespace: applications
spec:
  provider:
    aws:
      service: SecretsManager
      region: us-west-2
      auth:
        jwt:
          serviceAccountRef:
            name: external-secrets
EOF
```

## Container Security

### Image Security

```bash
# Use official base images
FROM node:18-alpine

# Run as non-root user
RUN addgroup -g 1000 app && \
    adduser -D -u 1000 -G app app
USER app

# Use specific versions (not latest)
FROM nginx:1.25.3-alpine

# Multi-stage builds to reduce attack surface
FROM golang:1.21 AS builder
WORKDIR /app
COPY . .
RUN go build -o app

FROM alpine:3.19
COPY --from=builder /app/app /app
USER 1000
CMD ["/app"]
```

### Image Scanning

```bash
# Install Trivy
brew install trivy

# Scan image
trivy image myapp:1.0

# Scan for HIGH and CRITICAL vulnerabilities only
trivy image --severity HIGH,CRITICAL myapp:1.0

# Fail on vulnerabilities
trivy image --exit-code 1 --severity CRITICAL myapp:1.0
```

### Image Policy

```yaml
# Use admission controller to enforce policies
# - Only allow images from approved registries
# - Require image scanning
# - Block images with critical vulnerabilities
```

## Audit Logging

### Enable Kubernetes Audit Logging

```yaml
# Audit policy (applied at cluster level)
apiVersion: audit.k8s.io/v1
kind: Policy
rules:
- level: Metadata
  omitStages:
  - RequestReceived
  resources:
  - group: ""
    resources: ["secrets", "configmaps"]
- level: Request
  verbs: ["create", "update", "patch", "delete"]
  resources:
  - group: ""
    resources: ["pods", "services", "deployments"]
```

### Audit Log Analysis

```bash
# View audit logs
kubectl logs -n kube-system kube-apiserver-* | grep audit

# Search for specific events
kubectl logs -n kube-system kube-apiserver-* | grep audit | jq '.verb == "delete"'

# Monitor secret access
kubectl logs -n kube-system kube-apiserver-* | grep audit | jq '.objectRef.resource == "secrets"'
```

## Compliance

### CIS Kubernetes Benchmark

```bash
# Install kube-bench
kubectl apply -f https://raw.githubusercontent.com/aquasecurity/kube-bench/main/job.yaml

# View results
kubectl logs job/kube-bench

# Remediate findings
# Follow recommendations in output
```

### Pod Security Standards Compliance

```bash
# Check namespace compliance
kubectl get namespaces -o custom-columns=NAME:.metadata.name,ENFORCE:.metadata.labels.pod-security\.kubernetes\.io/enforce

# Audit violations
kubectl label namespace applications pod-security.kubernetes.io/audit=restricted
kubectl get events -n applications | grep "violates PodSecurity"
```

## Incident Response

### Security Incident Checklist

1. **Detect**: Monitor alerts, logs, anomalies
2. **Contain**: Isolate affected resources
3. **Investigate**: Gather evidence, analyze
4. **Remediate**: Fix vulnerability, patch
5. **Recover**: Restore normal operations
6. **Learn**: Post-mortem, improve

### Isolate Compromised Pod

```bash
# Cordon node (prevent new pods)
kubectl cordon <node-name>

# Add network policy to block traffic
kubectl apply -f - <<EOF
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: isolate-pod
  namespace: <namespace>
spec:
  podSelector:
    matchLabels:
      app: <compromised-app>
  policyTypes:
  - Ingress
  - Egress
EOF

# Collect forensics
kubectl logs <pod-name> -n <namespace> > pod.log
kubectl describe pod <pod-name> -n <namespace> > pod-describe.txt

# Delete compromised pod
kubectl delete pod <pod-name> -n <namespace>
```

### Forensics Collection

```bash
# Create diagnostic bundle
kubectl cluster-info dump --output-directory=/tmp/incident-$(date +%Y%m%d)

# Collect pod logs
kubectl logs <pod-name> -n <namespace> --previous > previous.log
kubectl logs <pod-name> -n <namespace> > current.log

# Collect events
kubectl get events -n <namespace> --sort-by='.lastTimestamp' > events.log

# Export pod definition
kubectl get pod <pod-name> -n <namespace> -o yaml > pod.yaml

# Collect network policies
kubectl get networkpolicies -n <namespace> -o yaml > netpol.yaml
```

## Security Monitoring

### Key Metrics to Monitor

- Failed authentication attempts
- Unauthorized API calls
- Secret access patterns
- Network policy violations
- Pod security violations
- Image pull from unknown registries
- Privilege escalation attempts
- Unusual network traffic

### Alerting Rules

```yaml
# Alert on failed authentication
- alert: HighFailedAuthRate
  expr: rate(apiserver_audit_event_total{verb="create",objectRef_resource="tokenreviews",responseStatus_code!="200"}[5m]) > 5
  for: 5m
  labels:
    severity: warning
  annotations:
    summary: High rate of failed authentication attempts

# Alert on secret access
- alert: UnauthorizedSecretAccess
  expr: rate(apiserver_audit_event_total{objectRef_resource="secrets",verb="get",user_username!~"system:.*"}[5m]) > 10
  for: 5m
  labels:
    severity: critical
  annotations:
    summary: Unusual secret access pattern detected
```

## Security Checklist

### Pre-Production

- [ ] RBAC configured with least privilege
- [ ] Pod Security Standards enforced
- [ ] Network policies applied
- [ ] Secrets encrypted and managed properly
- [ ] Container images scanned
- [ ] mTLS enabled in service mesh
- [ ] Audit logging enabled
- [ ] Security monitoring configured
- [ ] Incident response plan documented
- [ ] Regular security reviews scheduled

### Ongoing

- [ ] Weekly security scan reports reviewed
- [ ] Monthly access reviews
- [ ] Quarterly penetration testing
- [ ] Regular secret rotation
- [ ] Security patches applied promptly
- [ ] Audit logs reviewed regularly
- [ ] Security training for team

## Security Tools

### Recommended Tools

- **Trivy**: Container image scanning
- **Falco**: Runtime security monitoring
- **OPA/Gatekeeper**: Policy enforcement
- **Vault**: Secret management
- **Cert-Manager**: Certificate management
- **Kube-bench**: CIS benchmark compliance
- **Kube-hunter**: Penetration testing

### Installing Falco (Runtime Security)

```bash
# Add Helm repository
helm repo add falcosecurity https://falcosecurity.github.io/charts
helm repo update

# Install Falco
helm install falco falcosecurity/falco \
  --namespace falco \
  --create-namespace \
  --set falco.grpc.enabled=true \
  --set falco.grpcOutput.enabled=true

# View Falco alerts
kubectl logs -n falco -l app=falco -f
```

## References

- [Kubernetes Security Best Practices](https://kubernetes.io/docs/concepts/security/)
- [CIS Kubernetes Benchmark](https://www.cisecurity.org/benchmark/kubernetes)
- [OWASP Kubernetes Security Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/Kubernetes_Security_Cheat_Sheet.html)
- [NSA Kubernetes Hardening Guide](https://media.defense.gov/2022/Aug/29/2003066362/-1/-1/0/CTR_KUBERNETES_HARDENING_GUIDANCE_1.2_20220829.PDF)
