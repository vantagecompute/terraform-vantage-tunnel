# Installs the Vantage auth proxy and tunnel client on a node over SSH, so
# Vantage can reach the node's slurmrestd through a proxy that checks the
# Vantage token on every request.
#
# Each component is one terraform_data resource that uploads a private staging
# directory (settings and an install script) and runs the script as root. The
# script is idempotent. A resource runs again only when its inputs change (a
# version, a setting, or the module's own scripts), so a second apply changes
# nothing. The proxy goes first, because the tunnel client delivers platform
# traffic to it.

locals {
  oidc_issuer = "${trim(var.oidc_base_url, "/")}/realms/vantage"

  # Fixed by the Vantage binaries, not part of the interface.
  arch              = "linux-amd64"
  token_path        = "/protocol/openid-connect/token"
  lock_file         = "/etc/vantage/artifacts.lock"
  staging_dir       = "/var/cache/vantage-tunnel"
  auth_proxy_dir    = "/etc/vantage/vantage-auth-proxy"
  tunnel_client_dir = "/etc/vantage/vantage-tunnel-client"
  run_as_root       = "if [ \"$(id -u)\" -eq 0 ]; then bash %s; else sudo -n bash %s; fi"

  # The auth proxy configuration is fixed on purpose: it listens on the
  # loopback address only, forwards to slurmrestd on this node (its default
  # upstream, 127.0.0.1:6820), and checks the Vantage token on every request.
  # There are no variables for it. The tunnel client delivers platform traffic
  # to the same address.
  proxy_listen_host  = "127.0.0.1"
  proxy_listen_port  = 8888
  proxy_forward_host = "localhost"

  # Values for the systemd env files sit inside double quotes, so a backslash
  # and a double quote must be escaped.
  env = {
    for name, value in {
      client_id     = var.client_id
      client_secret = var.client_secret
      cluster_name  = var.cluster_name
    } : name => replace(replace(value, "\\", "\\\\"), "\"", "\\\"")
  }

  # Settings for the install scripts, quoted for the shell. A component gets
  # the shared settings plus its own, so changing one component's version does
  # not rerun the other.
  shell_settings = {
    for group, settings in {
      common = {
        CLIENT_ID     = var.client_id
        CLIENT_SECRET = var.client_secret
        OIDC_ISSUER   = local.oidc_issuer
        TOKEN_PATH    = local.token_path
        ARTIFACTS_URL = var.artifacts_url
        ARCH          = local.arch
        LOCK_FILE     = local.lock_file
        STAGING_DIR   = local.staging_dir
      }
      auth_proxy = {
        AUTH_PROXY_VERSION = var.auth_proxy_version
        AUTH_PROXY_DIR     = local.auth_proxy_dir
      }
      tunnel_client = {
        CLIENT_VERSION    = var.client_version
        TUNNEL_CLIENT_DIR = local.tunnel_client_dir
      }
    } : group => { for name, value in settings : name => "'${replace(value, "'", "'\\''")}'" }
  }

  install_env = {
    for component in ["auth_proxy", "tunnel_client"] : component => templatefile(
      "${path.module}/templates/install.env.tftpl",
      { settings = merge(local.shell_settings.common, local.shell_settings[component]) }
    )
  }

  auth_proxy_env = templatefile("${path.module}/templates/vantage-auth-proxy.env.tftpl", {
    cluster_name = local.env.cluster_name
    oidc_issuer  = local.oidc_issuer
    client_id    = local.env.client_id
    listen_host  = local.proxy_listen_host
    listen_port  = local.proxy_listen_port
  })

  tunnel_client_env = templatefile("${path.module}/templates/vantage-tunnel-client.env.tftpl", {
    client_id     = local.env.client_id
    client_secret = local.env.client_secret
    vantage_url   = var.vantage_url
    forward_host  = local.proxy_forward_host
    listen_port   = local.proxy_listen_port
  })

  # One private staging directory per component on the node.
  stage = {
    auth_proxy    = "/tmp/vantage-tunnel-auth-proxy"
    tunnel_client = "/tmp/vantage-tunnel-client"
  }
}

resource "terraform_data" "auth_proxy" {
  triggers_replace = [sha256(join("\n", [
    local.install_env.auth_proxy,
    local.auth_proxy_env,
    file("${path.module}/scripts/lib.sh"),
    file("${path.module}/scripts/auth_proxy.sh"),
  ]))]

  connection {
    type        = "ssh"
    host        = var.host
    port        = var.ssh_port
    user        = var.ssh_user
    private_key = var.ssh_private_key
    agent       = false
  }

  provisioner "remote-exec" {
    inline = ["rm -rf ${local.stage.auth_proxy}", "mkdir -m 0700 ${local.stage.auth_proxy}"]
  }
  provisioner "file" {
    content     = local.install_env.auth_proxy
    destination = "${local.stage.auth_proxy}/install.env"
  }
  provisioner "file" {
    source      = "${path.module}/scripts/lib.sh"
    destination = "${local.stage.auth_proxy}/lib.sh"
  }
  provisioner "file" {
    source      = "${path.module}/scripts/auth_proxy.sh"
    destination = "${local.stage.auth_proxy}/auth_proxy.sh"
  }
  provisioner "file" {
    content     = local.auth_proxy_env
    destination = "${local.stage.auth_proxy}/vantage-auth-proxy.env"
  }
  provisioner "remote-exec" {
    inline = [format(local.run_as_root, "${local.stage.auth_proxy}/auth_proxy.sh", "${local.stage.auth_proxy}/auth_proxy.sh")]
  }
}

resource "terraform_data" "tunnel_client" {
  depends_on = [terraform_data.auth_proxy]

  triggers_replace = [sha256(join("\n", [
    local.install_env.tunnel_client,
    local.tunnel_client_env,
    file("${path.module}/scripts/lib.sh"),
    file("${path.module}/scripts/tunnel_client.sh"),
  ]))]

  connection {
    type        = "ssh"
    host        = var.host
    port        = var.ssh_port
    user        = var.ssh_user
    private_key = var.ssh_private_key
    agent       = false
  }

  provisioner "remote-exec" {
    inline = ["rm -rf ${local.stage.tunnel_client}", "mkdir -m 0700 ${local.stage.tunnel_client}"]
  }
  provisioner "file" {
    content     = local.install_env.tunnel_client
    destination = "${local.stage.tunnel_client}/install.env"
  }
  provisioner "file" {
    source      = "${path.module}/scripts/lib.sh"
    destination = "${local.stage.tunnel_client}/lib.sh"
  }
  provisioner "file" {
    source      = "${path.module}/scripts/tunnel_client.sh"
    destination = "${local.stage.tunnel_client}/tunnel_client.sh"
  }
  provisioner "file" {
    content     = local.tunnel_client_env
    destination = "${local.stage.tunnel_client}/vantage-tunnel-client.env"
  }
  provisioner "remote-exec" {
    inline = [format(local.run_as_root, "${local.stage.tunnel_client}/tunnel_client.sh", "${local.stage.tunnel_client}/tunnel_client.sh")]
  }
}
