# Applies the module against the stub CDN on a throwaway VM. Test use only.
# Set TF_VAR_host, TF_VAR_ssh_port, TF_VAR_ssh_user and TF_VAR_ssh_private_key.
variable "host" { type = string }
variable "ssh_port" { type = number }
variable "ssh_user" { type = string }
variable "ssh_private_key" {
  type      = string
  sensitive = true
}
variable "auth_proxy_version" {
  type    = string
  default = "latest"
}

module "tunnel" {
  source = "../"

  host            = var.host
  ssh_port        = var.ssh_port
  ssh_user        = var.ssh_user
  ssh_private_key = var.ssh_private_key

  client_id          = "test-cluster"
  client_secret      = "a \"quoted\" \\ it's secret"
  cluster_name       = "test-cluster"
  oidc_base_url      = "http://127.0.0.1:8099"
  artifacts_url      = "http://127.0.0.1:8099"
  vantage_url        = "https://vantage.example.test"
  auth_proxy_version = var.auth_proxy_version
}
