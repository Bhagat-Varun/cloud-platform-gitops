SHELL := /bin/bash

IMAGE        := varungucpc007/cloud-app
TAG          := $(shell git rev-parse --short=12 HEAD 2>/dev/null || echo 000000000000)
CHART        := charts/cloud-app
RELEASE      := cloud-app
APP_NS       := cloud-app
ARGO_NS      := argocd
KIND_CLUSTER := cloud-platform
KIND_BIN     := $(if $(filter Windows_NT,$(OS)),kind.exe,kind)
HOST         := app.localtest.me
ARGO_VERSION := v3.6.4

.DEFAULT_GOAL := help

.PHONY: help prereq venv install-dev lint fmt test coverage secret-check verify \
        compose-up compose-down compose-logs docker-build docker-run \
        kind-create kind-delete kind-load \
        tf-init-local tf-plan-local tf-apply-local tf-destroy-local \
        tf-init-aws tf-plan-aws tf-apply-aws tf-destroy-aws \
        helm-lint helm-template helm-install helm-upgrade helm-test \
        argocd-install argocd-status argocd-password argocd-ui \
        sealed-install sealed-key-backup sealed-seal dashboards-apply \
        observability-status load-test hpa-watch demo teardown

help: ## Show all targets
	@grep -hE '^[a-zA-Z_-]+:.*?## ' $(MAKEFILE_LIST) | sort | awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-22s\033[0m %s\n", $$1, $$2}'

# ---------- Step 0 / 1: local Python ----------
prereq: ## Print all pinned tool versions
	@{ \
	  echo "docker   : $$(docker --version)"; \
	  echo "compose  : $$(docker compose version --short)"; \
	  echo "kubectl  : $$(kubectl version --client -o yaml | grep gitVersion | head -1)"; \
	  echo "kind     : $$(kind version)"; \
	  echo "helm     : $$(helm version --short)"; \
	  echo "terraform: $$(terraform version -json | jq -r .terraform_version)"; \
	  echo "kubeseal : $$(kubeseal --version)"; \
	  echo "argocd   : $$(argocd version --client | head -1)"; \
	}

venv: ## Create the Python virtual environment
	python3 -m venv .venv
	.venv/bin/python -m pip install --upgrade pip

install-dev: ## Install pinned dev dependencies
	.venv/bin/python -m pip install -r app/requirements-dev.txt

lint: ## ruff check + format check
	.venv/bin/ruff check app --output-format=concise
	.venv/bin/ruff format --check app

fmt: ## Auto-format Python
	.venv/bin/ruff format app
	.venv/bin/ruff check app --fix

test: ## Run pytest with Redis mocked
	cd app && ../.venv/bin/pytest

coverage: ## Show the HTML coverage report
	cd app && ../.venv/bin/pytest --cov-report=html
	@echo "open app/htmlcov/index.html"

secret-check: ## Block plaintext secrets
	bash scripts/check-secrets.sh

verify: lint test secret-check helm-lint ## Run every local gate
	@echo "All local gates passed."

# ---------- Step 1: local app ----------
compose-up: ## Start FastAPI + Redis with docker compose
	docker compose up --build -d
	@echo "open http://localhost:8000/"

compose-down: ## Stop the local stack
	docker compose down -v

compose-logs: ## Tail both containers
	docker compose logs -f

docker-build: ## Build the image locally with the git SHA tag
	docker build -t $(IMAGE):$(TAG) app

docker-run: ## Run the image on port 8000
	docker run --rm -p 8000:8000 $(IMAGE):$(TAG)

# ---------- Step 3: infrastructure ----------
kind-create: ## Create the 1+2 node kind cluster via Terraform
	terraform -chdir=terraform/local-kind init
	terraform -chdir=terraform/local-kind apply -auto-approve -var 'kind_bin=$(KIND_BIN)'

kind-delete: ## Destroy the kind cluster via Terraform
	terraform -chdir=terraform/local-kind destroy -auto-approve -var 'kind_bin=$(KIND_BIN)'

kind-load: ## Load the locally built image into kind
	kind load docker-image $(IMAGE):$(TAG) --name $(KIND_CLUSTER)

tf-init-local: ## Terraform init (kind)
	terraform -chdir=terraform/local-kind init

tf-plan-local: ## Terraform plan (kind)
	terraform -chdir=terraform/local-kind plan

tf-apply-local: ## Terraform apply (kind)
	terraform -chdir=terraform/local-kind apply -auto-approve

tf-destroy-local: ## Terraform destroy (kind)
	terraform -chdir=terraform/local-kind destroy -auto-approve

tf-init-aws: ## [AWS-COSTS-MONEY] Bootstrap backend then init EKS
	terraform -chdir=terraform/aws-eks/bootstrap init
	terraform -chdir=terraform/aws-eks/bootstrap apply
	@echo "Copy the backend_hcl output into terraform/aws-eks/backend.hcl"
	terraform -chdir=terraform/aws-eks init -backend-config=terraform/aws-eks/backend.hcl

tf-plan-aws: ## [AWS-COSTS-MONEY] Plan EKS
	terraform -chdir=terraform/aws-eks plan -var-file=terraform/aws-eks/terraform.tfvars

tf-apply-aws: ## [AWS-COSTS-MONEY] Apply EKS (~0.34 USD/hour)
	terraform -chdir=terraform/aws-eks apply -var-file=terraform/aws-eks/terraform.tfvars

tf-destroy-aws: ## [AWS-COSTS-MONEY] MANDATORY teardown of EKS
	terraform -chdir=terraform/aws-eks destroy -var-file=terraform/aws-eks/terraform.tfvars

# ---------- Step 4: Helm ----------
helm-lint: ## Lint the cloud-app chart
	helm lint $(CHART)

helm-template: ## Render the chart to stdout
	helm template $(RELEASE) $(CHART) --namespace $(APP_NS)

helm-install: ## Install the chart directly (without Argo CD)
	helm upgrade --install $(RELEASE) $(CHART) --namespace $(APP_NS) --create-namespace --wait

helm-upgrade: ## Upgrade the direct install
	helm upgrade $(RELEASE) $(CHART) --namespace $(APP_NS) --wait

helm-test: ## Run the Helm test hook
	helm test $(RELEASE) -n $(APP_NS) --logs

# ---------- Step 5: Argo CD ----------
argocd-install: ## Install Argo CD and the root app
	bash scripts/bootstrap-argocd.sh

argocd-status: ## List Applications and their sync status
	kubectl get applications -n $(ARGO_NS)

argocd-password: ## Print the initial admin password
	kubectl -n $(ARGO_NS) get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d; echo

argocd-ui: ## Port-forward the Argo CD UI to localhost:8080
	kubectl -n $(ARGO_NS) port-forward svc/argocd-server 8080:443

# ---------- Step 6: Sealed Secrets ----------
sealed-install: ## Install the controller through Argo CD (root app does this)
	kubectl get sealedsecrets.bitnami.com -A || echo "Waiting for Argo CD to sync platform-sealed-secrets"

sealed-key-backup: ## Back up the private sealing key
	kubectl get secret -n kube-system -l sealedsecrets.bitnami.com/sealed-secrets-key=active -o yaml > sealed-secrets-key-backup.yaml
	@echo "Store sealed-secrets-key-backup.yaml in a password manager, NEVER in git."

SECRET_NAME ?= cloud-app-redis
NAMESPACE   ?= cloud-app
PASSWORD    ?= changeme
sealed-seal: ## Seal a secret: make sealed-seal SECRET_NAME=... NAMESPACE=... PASSWORD=...
	kubectl -n $(NAMESPACE) create secret generic $(SECRET_NAME) \
	  --from-literal=redis-password='$(PASSWORD)' --dry-run=client -o yaml \
	  | kubeseal -o yaml > platform/sealed-secrets/sealedsecret-$(SECRET_NAME).yaml
	@echo "Commit only the generated SealedSecret."

# ---------- Step 7: observability ----------
dashboards-apply: ## Load the Grafana dashboard ConfigMap
	kubectl create namespace monitoring --dry-run=client -o yaml | kubectl apply -f -
	kubectl create configmap cloud-app-red -n monitoring \
	  --from-file=cloud-app-red.json=dashboards/cloud-app-red.json \
	  --dry-run=client -o yaml \
	  | kubectl label --local -f - grafana_dashboard=1 -o yaml \
	  | kubectl apply -f -

observability-status: ## Show Prometheus, Grafana, Loki pods
	kubectl get pods -n monitoring -l app.kubernetes.io/name=prometheus
	kubectl get pods -n monitoring -l app.kubernetes.io/name=grafana
	kubectl get pods -n logging

grafana-ui: ## Port-forward Grafana to localhost:3000
	kubectl -n monitoring port-forward svc/kube-prometheus-stack-grafana 3000:80

# ---------- Step 4/7/11: demo ----------
load-test: ## Generate load for the HPA
	bash scripts/load-test.sh

hpa-watch: ## Watch the HPA scale
	kubectl get hpa -n $(APP_NS) -w

demo: ## Run the 3-minute walkthrough script
	bash scripts/demo.sh

teardown: ## Remove everything (explicit confirmation required)
	CONFIRM=YES bash scripts/teardown.sh
