# terraform-vantage-tunnel

A Terraform module that installs the Vantage tunnel client and the Vantage auth proxy on a Slurm node over SSH, so Vantage can reach the node's slurmrestd through a proxy that checks the Vantage token on every request.

- **vantage-auth-proxy** validates the Keycloak bearer token (signature, issuer, expiry and this cluster's audience), strips inbound `x-slurm-*` headers, and forwards to slurmrestd on the same node.
- **vantage-tunnel-client** connects the node to Vantage and delivers platform traffic to the proxy.

Terraform is the optional way to provision these components. The Ansible role [`vantage_tunnel`](https://github.com/vantagecompute/ansible-role-vantage_tunnel) installs the same things and is the default path of the Vantage Compute `v8x` tool, which is meant to apply this module on every Slurm single-node deployment on the Terraform path, with no opt-out; that `v8x` change is not made yet. You can apply the module to your own nodes today. It is independent of [`terraform-vantage-agents`](https://github.com/vantagecompute/terraform-vantage-agents) and can be applied on its own.

> Working name: the repository name for this module is provisional.

## Requirements

- Terraform 1.4 or newer.
- A node running Ubuntu 26.04 on x86_64. Other platforms are not supported yet.
- SSH access to the node as root, or as a user with passwordless `sudo`.
- `curl`, `python3` and `systemd` on the node (a stock Ubuntu 26.04 server has them).
- A Vantage cluster and its Keycloak client credentials.
- slurmrestd on the node at `127.0.0.1:6820`, which is where the proxy forwards.
- Outbound HTTPS from the node to the artifact CDN, the Keycloak realm and Vantage.

## Terms

- **slurmrestd** is Slurm's REST API service. The proxy forwards requests to it.
- **Keycloak and OIDC**: Keycloak is the sign-in service Vantage uses, and OIDC is the protocol it speaks. The cluster signs in with a client ID and secret and receives a short-lived token.
- **Audience**: the cluster ID written inside a token. The proxy rejects a token whose audience is another cluster.
- **Bearer token**: the login token a client sends in an `Authorization: Bearer ...` header. The proxy checks it before anything reaches Slurm.
- **x-slurm-* headers**: request headers that tell Slurm which user is calling. The proxy removes any it receives, so a caller cannot pretend to be someone else.
- **Loopback**: the address `127.0.0.1`, reachable only from the same machine. The proxy listens only there.
- **systemd-setup**: a command each Vantage binary has that installs itself as a systemd service (its own user, directories and unit file).
- **Tunnel**: an outbound connection from the node to Vantage, so Vantage can reach the node without an inbound firewall rule.

## Usage

```hcl
module "vantage_tunnel" {
  source = "github.com/vantagecompute/terraform-vantage-tunnel"

  host            = "10.0.0.5"
  ssh_user        = "ubuntu"
  ssh_private_key = file("~/.ssh/id_ed25519")

  client_id     = var.cluster_id
  client_secret = var.cluster_client_secret
  cluster_name  = "my-cluster"
  oidc_base_url = "https://auth.vantagecompute.ai"
  vantage_url   = "https://vantage.example.com"

  auth_proxy_version = "X.Y.Z"
  client_version     = "X.Y.Z"
}
```

## Variables

Required:

| Name | Meaning |
| --- | --- |
| `host` | IP address or DNS name of the node. |
| `ssh_user` | SSH user. Root, or a user with passwordless `sudo`. |
| `ssh_private_key` | The contents of the SSH private key (use `file()`), not a path. |
| `client_id` | The cluster's Keycloak client ID. The proxy uses it as the token audience. |
| `client_secret` | The client secret. |
| `cluster_name` | The cluster's name in Vantage. |
| `oidc_base_url` | Keycloak base URL without `/realms/vantage`, for example `https://auth.vantagecompute.ai`. |
| `vantage_url` | The Vantage platform URL the tunnel client connects to. |

Optional:

| Name | Default | Meaning |
| --- | --- | --- |
| `ssh_port` | `22` | SSH port of the node. |
| `artifacts_url` | `https://vantage-artifacts.vantagecompute.ai` | Where the binaries are downloaded from. |
| `auth_proxy_version` | `latest` | Auth proxy version. Pin it in production. |
| `client_version` | `latest` | Tunnel client version. Pin it in production. |

The auth proxy has no other settings. Its configuration is fixed and deployed as is: it listens on `127.0.0.1:8888` only, forwards to slurmrestd on the same node, and checks the Vantage token first. Any other configuration is unsupported. The output `installed_components` lists what the module installed.

## How it works

Each component is one `terraform_data` resource. It uploads a private staging directory to the node (settings and an install script), runs the script as root, and the script deletes the directory when it ends, so the secrets in it do not stay behind. The script gets a Keycloak token with the cluster's credentials, downloads the binary and its `.sha256` file from the artifact CDN, checks the checksum, and, when `/usr/bin` holds a different build, runs the binary's own `systemd-setup` command, which creates the service user, directories and unit. It then writes the root-only (`0600`) settings file, turns off the image's `.path` unit if there is one, and starts the service.

The proxy is installed first and the tunnel client second. A resource runs again only when its inputs change: a version, a setting, or the module's own scripts. A second `terraform apply` changes nothing, and changing one version reruns only that component. The scripts are idempotent too, so `terraform apply -replace=...` is safe and does not restart a service whose files did not change.

The module records what it installed, one line per binary (name, requested version, sha256), in `/etc/vantage/artifacts.lock`, the same file and format `v8x` and the Ansible roles write.

The checksum comes from the same CDN as the binary, so it catches a damaged download, not a compromised CDN.

## Things to know

- **`latest` is not tracked.** Terraform cannot see that the CDN's `latest` moved, so it does not reinstall. Pin versions, and to pick up a new `latest` run `terraform apply -replace='module.vantage_tunnel.terraform_data.auth_proxy'` (and the same for `tunnel_client`).
- **Protect your state.** Terraform stores the client secret in its state file, even though the variable is `sensitive`. Use an encrypted remote backend or restrict access to the state.
- **`terraform destroy` does not uninstall.** It forgets the resources and leaves the services on the node.

## Testing

`just lint` runs `terraform fmt`, `terraform validate` and `shellcheck`. `just test <user> <host> <port> <key>` prepares a throwaway Ubuntu 26.04 VM with a stub token endpoint and artifact server, applies the module to it, checks that a second plan is empty, and checks the result on the node. It proves the module's logic only. It does not prove the real binaries or the real `systemd-setup`; for that, apply the module to a host with a real cluster.

## License

Apache 2.0. See `LICENSE`.

## Copyright

Copyright 2025 Vantage Compute Corporation.
