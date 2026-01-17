.PHONY: help init deploy test clean validate lint

help: ## Show this help message
	@echo 'Usage: make [target]'
	@echo ''
	@echo 'Available targets:'
	@awk 'BEGIN {FS = ":.*?## "} /^[a-zA-Z_-]+:.*?## / {printf "  %-20s %s\n", $$1, $$2}' $(MAKEFILE_LIST)

init: ## Initialize Terraform and download dependencies
	cd terraform/environments/dev && terraform init

validate: ## Validate Terraform and Kubernetes manifests
	@echo "Validating Terraform..."
	cd terraform/environments/dev && terraform validate
	@echo "Validating Kubernetes manifests..."
	find kubernetes -name '*.yaml' | xargs kubectl apply --dry-run=client -f

lint: ## Lint code and manifests
	@echo "Linting shell scripts..."
	find scripts -name '*.sh' | xargs shellcheck
	@echo "Linting YAML files..."
	yamllint -c .yamllint kubernetes/

plan: ## Run Terraform plan
	cd terraform/environments/dev && terraform plan

apply: ## Apply Terraform changes
	cd terraform/environments/dev && terraform apply

deploy: ## Deploy platform components
	./scripts/deploy-platform.sh

test: ## Run platform tests
	./scripts/test-platform.sh

clean: ## Clean up platform components
	./scripts/cleanup-platform.sh

destroy: ## Destroy infrastructure
	cd terraform/environments/dev && terraform destroy

port-forward-grafana: ## Port forward to Grafana
	kubectl port-forward svc/prometheus-grafana -n monitoring 3000:80

port-forward-kibana: ## Port forward to Kibana
	kubectl port-forward svc/kibana -n logging 5601:5601

port-forward-argocd: ## Port forward to ArgoCD
	kubectl port-forward svc/argocd-server -n argocd 8080:443

port-forward-prometheus: ## Port forward to Prometheus
	kubectl port-forward svc/prometheus-kube-prometheus-prometheus -n monitoring 9090:9090

port-forward-jaeger: ## Port forward to Jaeger
	kubectl port-forward svc/jaeger-query -n istio-system 16686:16686

logs-monitoring: ## View monitoring stack logs
	kubectl logs -n monitoring -l app.kubernetes.io/name=prometheus --tail=100 -f

logs-logging: ## View logging stack logs
	kubectl logs -n logging -l app=fluentd --tail=100 -f

status: ## Check platform status
	@echo "=== Nodes ==="
	kubectl get nodes
	@echo ""
	@echo "=== Namespaces ==="
	kubectl get namespaces
	@echo ""
	@echo "=== Pods (all namespaces) ==="
	kubectl get pods --all-namespaces | grep -E "monitoring|logging|argocd|istio-system"

backup: ## Create backup
	velero backup create manual-backup-$$(date +%Y%m%d-%H%M%S) --wait

restore-latest: ## Restore from latest backup
	velero restore create --from-backup $$(velero backup get | grep Completed | head -1 | awk '{print $$1}')

update-docs: ## Update documentation
	@echo "Documentation is in docs/ directory"
	@echo "Update and commit changes to Git"

install-tools: ## Install required tools
	@echo "Installing required tools..."
	brew install kubectl terraform helm awscli jq yamllint shellcheck

version: ## Show versions of installed tools
	@echo "kubectl: $$(kubectl version --client --short 2>/dev/null || echo 'not installed')"
	@echo "terraform: $$(terraform version | head -1 || echo 'not installed')"
	@echo "helm: $$(helm version --short || echo 'not installed')"
	@echo "aws-cli: $$(aws --version || echo 'not installed')"
