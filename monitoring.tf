# Alerts on the in-cluster stateful workloads (ClickHouse, ZooKeeper).
#
# ClickHouse filled its data disk in Oct 2026 and silently dropped every Langfuse trace
# for ~6 weeks (ENG-2894). The disk crossed 80% around Oct 1, about three weeks before it
# filled, so this alert gives plenty of warning.
#
# Created only when var.alert_notification_channels is non-empty.

resource "google_monitoring_alert_policy" "data_volume_utilization" {
  count = length(var.alert_notification_channels) > 0 ? 1 : 0

  display_name = "${local.tag_name}: data volume above ${floor(var.volume_utilization_alert_threshold * 100)}%"
  combiner     = "OR"

  conditions {
    display_name = "ClickHouse/ZooKeeper data volume > ${floor(var.volume_utilization_alert_threshold * 100)}% for 15 min"

    condition_threshold {
      # Matches the "data" PVC of every pod in the namespace (ClickHouse shards and ZooKeeper).
      filter = join(" AND ", [
        "metric.type=\"kubernetes.io/pod/volume/utilization\"",
        "resource.type=\"k8s_pod\"",
        "resource.labels.cluster_name=\"${google_container_cluster.this.name}\"",
        "resource.labels.namespace_name=\"${kubernetes_namespace.langfuse.metadata[0].name}\"",
        "metric.labels.volume_name=\"data\"",
      ])
      comparison      = "COMPARISON_GT"
      threshold_value = var.volume_utilization_alert_threshold
      # 15 minutes so that brief spikes from ClickHouse merges (temporary part copies) don't page.
      duration = "900s"

      aggregations {
        alignment_period   = "300s"
        per_series_aligner = "ALIGN_MEAN"
      }

      trigger {
        count = 1
      }
    }
  }

  notification_channels = var.alert_notification_channels

  alert_strategy {
    auto_close = "86400s"
  }

  documentation {
    mime_type = "text/markdown"
    content   = <<-EOT
      A Langfuse data volume (ClickHouse or ZooKeeper) in GKE cluster `${google_container_cluster.this.name}`
      is over ${floor(var.volume_utilization_alert_threshold * 100)}% full. If a ClickHouse disk fills, merges and
      inserts fail, the Langfuse worker drops traces, and ClickHouse floods Cloud Logging (see ENG-2894).

      1. Find what is using space (run on the affected pod):
         `SELECT database, table, formatReadableSize(sum(bytes_on_disk)) FROM system.parts WHERE active GROUP BY 1, 2 ORDER BY sum(bytes_on_disk) DESC LIMIT 10`
      2. If `system.*` log tables dominate, check that their TTLs (clickhouse.extraOverrides in terraform.tfvars)
         are in effect, and truncate the largest ones.
      3. If Langfuse data dominates, grow the PVCs with
         `kubectl -n ${kubernetes_namespace.langfuse.metadata[0].name} patch pvc <name> -p '{"spec":{"resources":{"requests":{"storage":"<size>"}}}}'`,
         then raise clickhouse.persistence.size in terraform.tfvars to match.
         Changing it needs `kubectl delete sts langfuse-clickhouse-shard0 --cascade=orphan` before the apply.
         Grow first if a disk is 100% full, because TRUNCATE also needs free space.
    EOT
  }

  user_labels = {
    app = "langfuse"
  }
}
