# TLS Certificate
resource "google_compute_managed_ssl_certificate" "this" {
  name = var.name

  managed {
    domains = [var.domain]
  }
}

# SSL policy for the ingress load balancer's HTTPS frontend (ENG-2821).
# Without one, GCP applies the default COMPATIBLE profile with a TLS 1.0 minimum.
# TLS 1.3 stays enabled; it is negotiated whenever the client supports it.
resource "google_compute_ssl_policy" "this" {
  name            = var.name
  min_tls_version = var.ssl_policy_min_tls_version
  profile         = var.ssl_policy_profile
}

# Frontend config for the GKE ingress: HTTP->HTTPS redirect and SSL policy.
# Setting the policy here (not on the target proxy directly) keeps it in place when the
# GKE ingress controller reconciles or recreates the load balancer.
resource "kubernetes_manifest" "https_redirect" {
  manifest = {
    "apiVersion" = "networking.gke.io/v1beta1"
    "kind"       = "FrontendConfig"
    "metadata" = {
      "name"      = "https-redirect"
      "namespace" = kubernetes_namespace.langfuse.metadata[0].name
    }
    "spec" = {
      "redirectToHttps" = {
        enabled          = "true"
        responseCodeName = "PERMANENT_REDIRECT"
      }
      "sslPolicy" = google_compute_ssl_policy.this.name
    }
  }

  depends_on = [
    google_container_cluster.this
  ]
}
