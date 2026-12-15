variable "project_id" {
  description = "GCP Project ID"
  type        = string
}

variable "region" {
  description = "GCP region"
  type        = string
  default     = "us-central1"
}

variable "name" {
  description = "Name to use for or prefix resources with"
  type        = string
  default     = "langfuse"
}

variable "domain" {
  description = "Domain name used to host langfuse on (e.g., langfuse.company.com)"
  type        = string
}

variable "use_encryption_key" {
  description = "Whether or not to use an Encryption key for LLM API credential and integration credential store"
  type        = bool
  default     = true
}

variable "kubernetes_namespace" {
  description = "Namespace to deploy langfuse to"
  type        = string
  default     = "langfuse"
}

variable "subnetwork_cidr" {
  description = "CIDR block for Subnetwork"
  type        = string
  default     = "10.0.0.0/16"
}

variable "database_instance_tier" {
  description = "The machine type to use for the database instance"
  type        = string
  default     = "db-perf-optimized-N-2"
}

variable "database_instance_edition" {
  description = "The edition of the database instance"
  type        = string
  default     = "ENTERPRISE_PLUS"
}

variable "database_instance_availability_type" {
  description = "The availability type to use for the database instance"
  type        = string
  default     = "REGIONAL"
}

variable "database_backup_enabled" {
  description = "Whether to enable Cloud SQL automated backups"
  type        = bool
  default     = true
}

variable "database_pitr_enabled" {
  description = "Whether to enable Cloud SQL point-in-time recovery"
  type        = bool
  default     = true
}

variable "database_transaction_log_retention_days" {
  description = "Days of transaction logs kept for point-in-time recovery (Enterprise: 1-7, Enterprise Plus: 1-35)"
  type        = number
  default     = 7
}

variable "cache_tier" {
  description = "The service tier of the instance"
  type        = string
  default     = "STANDARD_HA"
}

variable "cache_memory_size_gb" {
  description = "Redis memory size in GB"
  type        = number
  default     = 1
}

variable "deletion_protection" {
  description = "Whether or not to enable deletion_protection on data sensitive resources"
  type        = bool
  default     = true
}

variable "langfuse_chart_version" {
  description = "Version of the Langfuse Helm chart to deploy"
  type        = string
  default     = "1.5.14"
}

variable "additional_helm_values" {
  description = "Additional Helm values to pass to the Langfuse Helm chart. Each entry is a YAML-encoded string that will be merged with the default values."
  type        = list(string)
  default     = []
}

variable "additional_env" {
  description = "Additional environment variables to add to the Langfuse container. Supports both direct values and Kubernetes valueFrom references (secrets, configMaps)."
  type = list(object({
    name = string
    # Direct value (mutually exclusive with valueFrom)
    value = optional(string)
    # Kubernetes valueFrom reference (mutually exclusive with value)
    valueFrom = optional(object({
      # Reference to a Secret key
      secretKeyRef = optional(object({
        name = string
        key  = string
      }))
      # Reference to a ConfigMap key
      configMapKeyRef = optional(object({
        name = string
        key  = string
      }))
    }))
  }))
  default = []

  validation {
    condition = alltrue([
      for env in var.additional_env :
      (env.value != null && env.valueFrom == null) || (env.value == null && env.valueFrom != null)
    ])
    error_message = "Each environment variable must have either 'value' or 'valueFrom' specified, but not both."
  }
}

variable "master_authorized_networks" {
  description = "List of CIDR blocks authorized to access the Kubernetes master endpoint. An empty list blocks all public access. Include your VPC subnet CIDR to allow in-cluster access."
  type = list(object({
    cidr_block   = string
    display_name = optional(string, "")
  }))
  default = []
}

variable "create_dns_zone" {
  description = "Whether to create a Google Cloud DNS managed zone. Set to `false` if you manage DNS externally."
  type        = bool
  default     = true
}

variable "alert_notification_channels" {
  description = "Cloud Monitoring notification channels (projects/<project>/notificationChannels/<id>) that Langfuse alert policies notify. Leave empty to create no alert policies."
  type        = list(string)
  default     = []
}

variable "volume_utilization_alert_threshold" {
  description = "Fraction (0-1) of a ClickHouse or ZooKeeper data volume in use that triggers an alert after 15 minutes."
  type        = number
  default     = 0.8

  validation {
    condition     = var.volume_utilization_alert_threshold > 0 && var.volume_utilization_alert_threshold < 1
    error_message = "volume_utilization_alert_threshold must be between 0 and 1 (exclusive)."
  }
}

variable "ssl_policy_min_tls_version" {
  description = "Minimum TLS version the ingress load balancer accepts from clients. TLS 1.3 stays enabled."
  type        = string
  default     = "TLS_1_2"

  validation {
    condition     = contains(["TLS_1_0", "TLS_1_1", "TLS_1_2", "TLS_1_3"], var.ssl_policy_min_tls_version)
    error_message = "ssl_policy_min_tls_version must be one of TLS_1_0, TLS_1_1, TLS_1_2 or TLS_1_3."
  }
}

variable "ssl_policy_profile" {
  description = "Cipher profile of the ingress load balancer's SSL policy: COMPATIBLE, MODERN or RESTRICTED. A TLS_1_3 minimum requires RESTRICTED."
  type        = string
  default     = "MODERN"

  validation {
    condition     = contains(["COMPATIBLE", "MODERN", "RESTRICTED"], var.ssl_policy_profile)
    error_message = "ssl_policy_profile must be one of COMPATIBLE, MODERN or RESTRICTED."
  }
}
