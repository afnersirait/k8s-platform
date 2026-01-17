# Disaster Recovery Guide

## Overview

This guide covers backup, recovery, and business continuity procedures for the Kubernetes platform.

## Recovery Objectives

- **RTO (Recovery Time Objective)**: < 1 hour
- **RPO (Recovery Point Objective)**: < 15 minutes

## Backup Strategy

### What to Backup

1. **Infrastructure as Code**: Terraform state
2. **Kubernetes Manifests**: Git repository
3. **Persistent Data**: Volumes, databases
4. **Secrets**: Sealed secrets in Git
5. **Configuration**: ConfigMaps, custom resources
6. **Monitoring Data**: Prometheus, Grafana dashboards

### Backup Frequency

- **Infrastructure**: On every change (Terraform state)
- **Manifests**: Continuous (Git commits)
- **Persistent Volumes**: Daily snapshots
- **Elasticsearch**: Daily snapshots
- **Prometheus**: Continuous (persistent storage)
- **Secrets**: On creation/update (sealed secrets)

## Infrastructure Backup

### Terraform State

```bash
# State is stored in S3 with versioning enabled
aws s3 ls s3://k8s-platform-terraform-state/

# Download state backup
aws s3 cp s3://k8s-platform-terraform-state/dev/terraform.tfstate ./backup/

# List versions
aws s3api list-object-versions \
  --bucket k8s-platform-terraform-state \
  --prefix dev/terraform.tfstate
```

### Restore Infrastructure

```bash
cd terraform/environments/dev

# Restore from backup if needed
aws s3 cp s3://k8s-platform-terraform-state/dev/terraform.tfstate ./terraform.tfstate

# Re-apply infrastructure
terraform init
terraform plan
terraform apply
```

## Kubernetes Backup

### Using Velero

#### Install Velero

```bash
# Add Helm repository
helm repo add vmware-tanzu https://vmware-tanzu.github.io/helm-charts
helm repo update

# Install Velero
helm install velero vmware-tanzu/velero \
  --namespace velero \
  --create-namespace \
  --set configuration.provider=aws \
  --set configuration.backupStorageLocation.bucket=k8s-platform-backups \
  --set configuration.backupStorageLocation.config.region=us-west-2 \
  --set configuration.volumeSnapshotLocation.config.region=us-west-2 \
  --set initContainers[0].name=velero-plugin-for-aws \
  --set initContainers[0].image=velero/velero-plugin-for-aws:v1.8.0 \
  --set initContainers[0].volumeMounts[0].mountPath=/target \
  --set initContainers[0].volumeMounts[0].name=plugins
```

#### Create Backup Schedule

```bash
# Backup all namespaces daily
velero schedule create daily-backup \
  --schedule="0 2 * * *" \
  --ttl 720h

# Backup specific namespace
velero backup create monitoring-backup \
  --include-namespaces monitoring \
  --wait

# Backup with volume snapshots
velero backup create full-backup \
  --snapshot-volumes \
  --wait
```

#### Manual Backup

```bash
# Backup entire cluster
velero backup create cluster-backup-$(date +%Y%m%d) \
  --snapshot-volumes \
  --wait

# Backup specific resources
velero backup create app-backup \
  --include-namespaces applications \
  --include-resources deployments,services,configmaps \
  --wait

# Check backup status
velero backup describe cluster-backup-20240117
velero backup logs cluster-backup-20240117
```

### Persistent Volume Snapshots

#### AWS EBS Snapshots

```bash
# List volumes
aws ec2 describe-volumes \
  --filters "Name=tag:kubernetes.io/cluster/k8s-platform-dev,Values=owned"

# Create snapshot
aws ec2 create-snapshot \
  --volume-id vol-xxxxx \
  --description "Backup $(date +%Y-%m-%d)" \
  --tag-specifications 'ResourceType=snapshot,Tags=[{Key=Name,Value=k8s-backup}]'

# List snapshots
aws ec2 describe-snapshots --owner-ids self

# Automated snapshots via Data Lifecycle Manager
aws dlm create-lifecycle-policy \
  --execution-role-arn arn:aws:iam::ACCOUNT:role/AWSDataLifecycleManagerDefaultRole \
  --description "Daily EBS snapshots" \
  --state ENABLED \
  --policy-details file://dlm-policy.json
```

#### Snapshot Policy

```json
{
  "PolicyType": "EBS_SNAPSHOT_MANAGEMENT",
  "ResourceTypes": ["VOLUME"],
  "TargetTags": [
    {
      "Key": "kubernetes.io/cluster/k8s-platform-dev",
      "Value": "owned"
    }
  ],
  "Schedules": [
    {
      "Name": "DailySnapshots",
      "CreateRule": {
        "Interval": 24,
        "IntervalUnit": "HOURS",
        "Times": ["03:00"]
      },
      "RetainRule": {
        "Count": 30
      },
      "CopyTags": true
    }
  ]
}
```

## Application Data Backup

### Elasticsearch Backup

```bash
# Create snapshot repository
kubectl exec -it elasticsearch-0 -n logging -- curl -X PUT "localhost:9200/_snapshot/backup" \
  -H 'Content-Type: application/json' -d'
{
  "type": "s3",
  "settings": {
    "bucket": "k8s-platform-elasticsearch-backups",
    "region": "us-west-2",
    "base_path": "elasticsearch"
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

# List snapshots
kubectl exec -it elasticsearch-0 -n logging -- curl "localhost:9200/_snapshot/backup/_all?pretty"

# Automated snapshots via CronJob
apiVersion: batch/v1
kind: CronJob
metadata:
  name: elasticsearch-backup
  namespace: logging
spec:
  schedule: "0 2 * * *"
  jobTemplate:
    spec:
      template:
        spec:
          containers:
          - name: backup
            image: curlimages/curl:latest
            command:
            - sh
            - -c
            - |
              curl -X PUT "elasticsearch:9200/_snapshot/backup/snapshot_$(date +%Y%m%d)" \
                -H 'Content-Type: application/json' -d'
              {
                "indices": "kubernetes-*",
                "ignore_unavailable": true,
                "include_global_state": false
              }'
          restartPolicy: OnFailure
```

### Prometheus Backup

Prometheus data is stored in persistent volumes. Use Velero or volume snapshots for backup.

```bash
# Backup Prometheus PVC
velero backup create prometheus-backup \
  --include-namespaces monitoring \
  --include-resources persistentvolumeclaims,persistentvolumes \
  --wait
```

### Database Backup (if applicable)

```bash
# PostgreSQL backup example
kubectl exec -it postgres-0 -n applications -- \
  pg_dump -U postgres mydb > backup-$(date +%Y%m%d).sql

# Upload to S3
aws s3 cp backup-$(date +%Y%m%d).sql s3://k8s-platform-db-backups/
```

## Recovery Procedures

### Complete Cluster Recovery

#### 1. Restore Infrastructure

```bash
cd terraform/environments/dev
terraform init
terraform apply
```

#### 2. Configure kubectl

```bash
aws eks update-kubeconfig --name k8s-platform-dev --region us-west-2
kubectl get nodes
```

#### 3. Restore Platform Components

```bash
# Option A: Re-deploy from scratch
./scripts/deploy-platform.sh

# Option B: Restore from Velero backup
velero restore create --from-backup cluster-backup-20240117
```

#### 4. Verify Platform

```bash
./scripts/test-platform.sh
kubectl get pods --all-namespaces
```

#### 5. Restore Application Data

```bash
# Restore Elasticsearch
kubectl exec -it elasticsearch-0 -n logging -- curl -X POST "localhost:9200/_snapshot/backup/snapshot_20240117/_restore" \
  -H 'Content-Type: application/json' -d'
{
  "indices": "kubernetes-*",
  "ignore_unavailable": true,
  "include_global_state": false
}'

# Restore databases
kubectl exec -it postgres-0 -n applications -- \
  psql -U postgres mydb < backup-20240117.sql
```

### Partial Recovery

#### Restore Single Namespace

```bash
velero restore create monitoring-restore \
  --from-backup monitoring-backup \
  --include-namespaces monitoring
```

#### Restore Specific Resources

```bash
velero restore create app-restore \
  --from-backup full-backup \
  --include-namespaces applications \
  --include-resources deployments,services
```

#### Restore from Volume Snapshot

```bash
# Create PV from snapshot
aws ec2 create-volume \
  --snapshot-id snap-xxxxx \
  --availability-zone us-west-2a \
  --volume-type gp3

# Create PVC pointing to restored volume
kubectl apply -f - <<EOF
apiVersion: v1
kind: PersistentVolume
metadata:
  name: restored-pv
spec:
  capacity:
    storage: 100Gi
  accessModes:
  - ReadWriteOnce
  awsElasticBlockStore:
    volumeID: vol-xxxxx
    fsType: ext4
EOF
```

## Testing Recovery

### Regular DR Drills

Schedule quarterly disaster recovery drills:

1. **Week 1**: Test infrastructure recovery
2. **Week 2**: Test platform component recovery
3. **Week 3**: Test application data recovery
4. **Week 4**: Test complete cluster recovery

### DR Drill Checklist

- [ ] Notify team of drill
- [ ] Document start time
- [ ] Execute recovery procedure
- [ ] Verify all services
- [ ] Document issues encountered
- [ ] Calculate actual RTO/RPO
- [ ] Update procedures
- [ ] Conduct post-drill review

### Automated Testing

```bash
#!/bin/bash
# dr-test.sh - Automated DR test

# Create test backup
velero backup create dr-test-backup --wait

# Simulate disaster (delete namespace)
kubectl delete namespace dr-test

# Restore
velero restore create dr-test-restore --from-backup dr-test-backup --wait

# Verify
kubectl get all -n dr-test

# Cleanup
kubectl delete namespace dr-test
velero backup delete dr-test-backup
velero restore delete dr-test-restore
```

## High Availability

### Multi-AZ Deployment

- Nodes distributed across 3 availability zones
- Persistent volumes with zone-aware provisioning
- Load balancers with cross-zone load balancing

### Pod Distribution

```yaml
# Pod anti-affinity for HA
affinity:
  podAntiAffinity:
    requiredDuringSchedulingIgnoredDuringExecution:
    - labelSelector:
        matchExpressions:
        - key: app
          operator: In
          values:
          - myapp
      topologyKey: topology.kubernetes.io/zone
```

### Pod Disruption Budgets

```yaml
apiVersion: policy/v1
kind: PodDisruptionBudget
metadata:
  name: myapp-pdb
spec:
  minAvailable: 2
  selector:
    matchLabels:
      app: myapp
```

## Monitoring & Alerting

### Backup Monitoring

```yaml
# Alert on backup failures
- alert: VeleroBackupFailed
  expr: velero_backup_failure_total > 0
  for: 5m
  labels:
    severity: critical
  annotations:
    summary: "Velero backup failed"
    description: "Backup {{ $labels.schedule }} has failed"

# Alert on old backups
- alert: NoRecentBackup
  expr: time() - velero_backup_last_successful_timestamp > 86400
  for: 1h
  labels:
    severity: warning
  annotations:
    summary: "No recent backup"
    description: "No successful backup in the last 24 hours"
```

### Recovery Monitoring

```yaml
# Alert on restore failures
- alert: VeleroRestoreFailed
  expr: velero_restore_failed_total > 0
  for: 5m
  labels:
    severity: critical
  annotations:
    summary: "Velero restore failed"
```

## Documentation

### Runbook Location

- **Primary**: `/docs/disaster-recovery.md` (this file)
- **Backup**: S3 bucket `s3://k8s-platform-docs/`
- **Offline**: Printed copy in safe location

### Contact Information

- **Platform Team**: platform-team@example.com
- **On-Call**: PagerDuty
- **Escalation**: CTO, VP Engineering

### Recovery Time Estimates

| Scenario | Estimated Time | Priority |
|----------|---------------|----------|
| Single pod failure | < 5 minutes | P4 |
| Node failure | < 10 minutes | P3 |
| Namespace corruption | < 30 minutes | P2 |
| Complete cluster loss | < 1 hour | P1 |
| Data center failure | < 2 hours | P0 |

## Compliance

### Backup Retention

- **Daily backups**: 30 days
- **Weekly backups**: 90 days
- **Monthly backups**: 1 year
- **Yearly backups**: 7 years (compliance)

### Audit Trail

All backup and restore operations are logged:
- Velero logs in CloudWatch
- S3 access logs
- Kubernetes audit logs
- Manual operations documented in tickets

## Best Practices

1. **Test backups regularly** - Untested backups are useless
2. **Automate everything** - Manual processes fail
3. **Document procedures** - Keep runbooks updated
4. **Monitor backup health** - Alert on failures
5. **Encrypt backups** - Protect sensitive data
6. **Version control** - Track infrastructure changes
7. **Practice recovery** - Regular DR drills
8. **Measure RTO/RPO** - Track actual vs. target

## References

- [Velero Documentation](https://velero.io/docs/)
- [AWS Backup](https://docs.aws.amazon.com/aws-backup/)
- [Kubernetes Backup Best Practices](https://kubernetes.io/docs/tasks/administer-cluster/backup/)
