# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What This Repo Does

Deploys [Langfuse](https://langfuse.com) (open-source LLM observability platform) on GCP using Terraform. Manages a full stack: GKE Autopilot, Cloud SQL (PostgreSQL 15), Cloud Memorystore (Redis), Cloud Storage, Cloud DNS, and a Helm-based Langfuse deployment with ClickHouse.

Can be used as a root configuration (with `terraform.tfvars`) or consumed as a reusable Terraform module.

## Common Commands

```bash
# Initialize (required after cloning or adding providers)
terraform init -backend-config=backend.tfvars

# Preview changes
terraform plan

# Apply — see two-phase deployment note below
terraform apply

# Target specific resources
terraform apply -target=google_container_cluster.langfuse

# Destroy (deletion_protection must be false first)
terraform destroy
```

## Two-Phase Deployment

The DNS zone and GKE cluster must exist before the full stack can be applied, because Kubernetes/Helm providers depend on the cluster. Follow this order:

```bash
# Phase 1: GCP infrastructure only
terraform apply \
  -target=google_dns_managed_zone.langfuse \
  -target=google_container_cluster.langfuse

# Phase 2: Everything else
terraform apply
```

After phase 1, delegate the DNS zone's nameservers at your registrar before continuing.

## Architecture

Files are organized by GCP service domain:

| File | What it manages |
|------|----------------|
| `vpc.tf` | VPC, subnetwork, Cloud Router, NAT, firewall, private service connection |
| `gke.tf` | GKE Autopilot cluster with Workload Identity |
| `postgres.tf` | Cloud SQL PostgreSQL 15 (private IP only, auto-generated password) |
| `redis.tf` | Cloud Memorystore Redis with TLS and auth |
| `storage.tf` | GCS bucket with Workload Identity IAM bindings |
| `dns.tf` | Cloud DNS zone (optional) and A record pointing to ingress IP |
| `tls.tf` | Google-managed SSL cert, SSL policy (TLS 1.2 minimum), and FrontendConfig (HTTP→HTTPS redirect, SSL policy) |
| `secrets.tf` | Secret Manager secret for enterprise encryption key |
| `langfuse.tf` | Helm release, Kubernetes namespace/secrets, service account |
| `clickhouse.tf` | ClickHouse password generation |
| `static-ip.tf` | Global static IP for the ingress load balancer |

**Provider chaining**: `provider.tf` configures the Kubernetes and Helm providers dynamically using the GKE cluster outputs, which is why GCP infrastructure must be applied before Kubernetes resources.

**Workload Identity**: The `google_service_account.langfuse` SA is bound to the Kubernetes service account via Workload Identity, granting GCS and Secret Manager access without static credentials.

**Secrets**: All passwords (PostgreSQL, Redis, ClickHouse) and Langfuse secrets (salt, NextAuth, encryption key) are randomly generated and stored in a Kubernetes secret. The enterprise encryption key is additionally stored in GCP Secret Manager.

## Key Variables

The active deployment (`terraform.tfvars`) targets:
- **Project**: `ringed-cell-357023`
- **Domain**: `langfuse.kouperhealth.com`
- **Database**: Enterprise edition, `db-custom-2-7680` (2 vCPU, 7.5 GB), Regional HA
- **Redis**: Standard HA, 1GB

To pass additional environment variables to Langfuse pods, use the `additional_env` variable (map of strings). To override Helm values, use `additional_helm_values` (raw YAML string).

## SSL Certificates

Google-managed SSL certificates take 20–60 minutes to provision after the load balancer IP is assigned. This is expected behavior — the Langfuse UI will show an SSL error until provisioning completes.

## State Files

State is stored remotely in GCS: `gs://kouper-prod-terraform-state/terraform/state/langfuse/` (the shared prod state bucket, also used by temporal and primus). The backend is declared as an empty `backend "gcs" {}` in `versions.tf`, with its settings in `backend.tfvars`. Initialize with:

```bash
terraform init -backend-config=backend.tfvars
```

The GCS backend locks state during applies. Do not keep or apply against local `terraform.tfstate` files.
