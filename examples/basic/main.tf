variable "ssh_private_key_file" {
  type    = string
  default = "~/.ssh/id_ed25519"
}
variable "client_secret" {
  type      = string
  sensitive = true
}

module "vantage_tunnel" {
  source = "../.."

  host            = "10.0.0.5"
  ssh_user        = "ubuntu"
  ssh_private_key = file(pathexpand(var.ssh_private_key_file))

  client_id     = "my-cluster-id"
  client_secret = var.client_secret
  cluster_name  = "my-cluster"
  oidc_base_url = "https://auth.vantagecompute.ai"
  vantage_url   = "https://vantage.example.com"
}
