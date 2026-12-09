# GCP Project Configuration
project_id = "ringed-cell-357023"
region     = "us-central1"

# Langfuse Configuration
domain = "langfuse.kouperhealth.com"
name   = "primus-langfuse"

# Kubernetes Configuration
kubernetes_namespace = "primus-langfuse"
subnetwork_cidr      = "10.0.0.0/16"

# Database Configuration
database_instance_tier              = "db-custom-2-7680"
database_instance_availability_type = "REGIONAL"
database_instance_edition           = "ENTERPRISE"

# Cache Configuration
cache_tier           = "STANDARD_HA"
cache_memory_size_gb = 1

# Langfuse Helm Chart
langfuse_chart_version = "1.5.14"

# ClickHouse overrides (Bitnami clickhouse subchart 8.0.5 / ClickHouse 25.2.1 in chart 1.5.14).
#
# Why: ClickHouse keeps its own system log tables (trace_log, metric_log, ...) forever by
# default. By Dec 2026 they were ~11 GiB of the 16 GiB data disk vs ~4 GiB of real Langfuse
# data. The disk filled around 2026-10-19, ClickHouse went into a merge/fetch retry loop,
# and its stderr (all tagged ERROR by GKE) drove ~400 GiB/day of Cloud Logging ingestion
# (~$6k/month in Nov 2026).
#
# - logLevel: the chart renders this into <logger><level>; "information" is the chart default.
# - extraOverrides: mounted as conf.d/extra-configmap; adds a TTL per system log table.
#   After rollout, ClickHouse may rename an existing system table to <name>_0 because its
#   definition changed. Drop those manually on every replica.
#
# - persistence.size: matches the live PVCs. They were grown by hand from 8Gi to 16Gi earlier,
#   then to 32Gi on 2026-12-05 (ENG-2894). The chart default is 8Gi.
#   persistence.size lives in the StatefulSet's volumeClaimTemplates, which Kubernetes treats
#   as immutable. Whenever this value changes:
#     1. Grow the live PVCs first:
#        kubectl -n primus-langfuse patch pvc data-langfuse-clickhouse-shard0-<0|1|2> \
#          -p '{"spec":{"resources":{"requests":{"storage":"<size>"}}}}'
#        (changing the template never resizes existing PVCs)
#     2. Immediately before `terraform apply`:
#        kubectl -n primus-langfuse delete sts langfuse-clickhouse-shard0 --cascade=orphan
#        (the pods keep running; the helm upgrade recreates the StatefulSet and adopts them)
#   Skipping step 2 makes the helm upgrade fail with "spec: Forbidden: updates to statefulset
#   spec for fields other than ...".
#
# - zookeeper: the chart defaults ZooKeeper to heapSize 1024 (MB) inside the "micro"
#   resources preset (384Mi limit), so the JVM outgrows its container. By Dec 2026 the pods
#   were OOMKilled every 15-40 minutes (1600+ restarts). Keep the heap at about half the
#   memory limit so metaspace, threads and buffers also fit.
additional_helm_values = [
  <<-EOT
  clickhouse:
    zookeeper:
      heapSize: 512
      resources:
        requests:
          cpu: 250m
          memory: 1Gi
        limits:
          cpu: 500m
          memory: 1Gi
    logLevel: warning
    persistence:
      size: 32Gi
    extraOverrides: |
      <clickhouse>
        <!-- High-volume diagnostic tables: keep 7 days -->
        <trace_log><ttl>event_date + INTERVAL 7 DAY DELETE</ttl></trace_log>
        <metric_log><ttl>event_date + INTERVAL 7 DAY DELETE</ttl></metric_log>
        <asynchronous_metric_log><ttl>event_date + INTERVAL 7 DAY DELETE</ttl></asynchronous_metric_log>
        <text_log><ttl>event_date + INTERVAL 7 DAY DELETE</ttl></text_log>
        <latency_log><ttl>event_date + INTERVAL 7 DAY DELETE</ttl></latency_log>
        <processors_profile_log><ttl>event_date + INTERVAL 7 DAY DELETE</ttl></processors_profile_log>
        <!-- Small but useful for debugging: keep 30 days -->
        <query_log><ttl>event_date + INTERVAL 30 DAY DELETE</ttl></query_log>
        <part_log><ttl>event_date + INTERVAL 30 DAY DELETE</ttl></part_log>
      </clickhouse>
  EOT
]

# Alerting (monitoring.tf). Pages when a ClickHouse or ZooKeeper data volume stays above
# 80% for 15 minutes. Channel: "Rootly" (webhook_basicauth) in ringed-cell-357023.
alert_notification_channels = [
  "projects/ringed-cell-357023/notificationChannels/8606230538427822459",
]

# EE license key — value is sourced from GCP Secret Manager (see secrets.tf /
# ee_license_key_secret_name output), not stored here. Push the real key with:
#   gcloud secrets versions add <ee_license_key_secret_name> --data-file=-
additional_env = [
  {
    name = "LANGFUSE_EE_LICENSE_KEY"
    valueFrom = {
      secretKeyRef = {
        name = "langfuse"
        key  = "ee-license-key"
      }
    }
  }
]

# GKE Control Plane Access — add your public IP(s) here (run: gcloud compute addresses list or curl -s ifconfig.me)
master_authorized_networks = [
  # Jamf Trust VPN egress IPs — US West
  { cidr_block = "52.35.167.128/32", display_name = "jamf-us-west-1" },
  { cidr_block = "54.68.255.75/32",  display_name = "jamf-us-west-2" },
  { cidr_block = "54.186.76.74/32",  display_name = "jamf-us-west-3" },
  # Jamf Trust VPN egress IPs — US East
  { cidr_block = "54.209.62.128/32", display_name = "jamf-us-east-1" },
  { cidr_block = "52.200.243.25/32", display_name = "jamf-us-east-2" },
  { cidr_block = "54.165.60.253/32", display_name = "jamf-us-east-3" },
  # Individual IPs (Jamf Trust is split-tunnel — add each developer's ISP IP as needed)
  # { cidr_block = "136.56.29.170/32", display_name = "andrew" },
]
