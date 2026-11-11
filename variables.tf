# ---- How to reach the node ---------------------------------------------------

variable "host" {
  description = "IP address or DNS name of the node that already runs Slurm."
  type        = string

  validation {
    condition     = length(var.host) > 0
    error_message = "host must not be empty."
  }
}

variable "ssh_user" {
  description = "SSH user on the node. It must be root or have passwordless sudo."
  type        = string

  validation {
    condition     = length(var.ssh_user) > 0
    error_message = "ssh_user must not be empty."
  }
}

variable "ssh_private_key" {
  description = "Contents of the SSH private key, for example file(\"~/.ssh/id_ed25519\"). It is the key itself, not a path."
  type        = string
  sensitive   = true
}

variable "ssh_port" {
  description = "SSH port of the node."
  type        = number
  default     = 22
}

# ---- Who the cluster is ------------------------------------------------------

variable "client_id" {
  description = "The cluster's Keycloak client ID. The auth proxy uses it as the token audience, and the tunnel client signs in with it."
  type        = string

  validation {
    condition     = length(var.client_id) > 0 && !can(regex("[\\r\\n]", var.client_id))
    error_message = "client_id must be set and must not contain a line break."
  }
}

variable "client_secret" {
  description = "The cluster's Keycloak client secret."
  type        = string
  sensitive   = true

  validation {
    condition     = length(var.client_secret) > 0 && !can(regex("[\\r\\n]", var.client_secret))
    error_message = "client_secret must be set and must not contain a line break."
  }
}

variable "cluster_name" {
  description = "The cluster's name in Vantage."
  type        = string

  validation {
    condition     = length(var.cluster_name) > 0 && !can(regex("[\\r\\n]", var.cluster_name))
    error_message = "cluster_name must be set and must not contain a line break."
  }
}

variable "oidc_base_url" {
  description = "Keycloak base URL without /realms/vantage, for example https://auth.vantagecompute.ai."
  type        = string

  validation {
    condition     = can(regex("^https?://", var.oidc_base_url))
    error_message = "oidc_base_url must start with http:// or https://."
  }
}

variable "vantage_url" {
  description = "The Vantage platform URL the tunnel client connects to."
  type        = string

  validation {
    condition     = length(var.vantage_url) > 0 && !can(regex("[\\r\\n]", var.vantage_url))
    error_message = "vantage_url must be set and must not contain a line break."
  }
}

# ---- Where things come from --------------------------------------------------

variable "artifacts_url" {
  description = "Where the binaries are downloaded from."
  type        = string
  default     = "https://vantage-artifacts.vantagecompute.ai"
}

variable "auth_proxy_version" {
  description = "vantage-auth-proxy version. \"latest\" can change under you, and Terraform will not notice, so pin it in production."
  type        = string
  default     = "latest"
}

variable "client_version" {
  description = "vantage-tunnel-client version. Pin it in production."
  type        = string
  default     = "latest"
}
