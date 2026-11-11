#!/bin/bash
# Check what the module left on the node. Test use only. Run as root:
#   ssh user@vm 'sudo bash -s' < tests/verify.sh
set -uo pipefail
fail=0
check() { # check "description" command...
  local what=$1
  shift
  if "$@" >/dev/null 2>&1; then echo "ok    $what"; else echo "FAIL  $what"; fail=1; fi
}
# shellcheck disable=SC2317,SC2329  # called through check(); the code differs by shellcheck version
mode_owner() { [ "$(stat -c '%a %U' "$1")" = "$2 $3" ]; }

check "auth proxy env is 0600 root" mode_owner /etc/vantage/vantage-auth-proxy/env 600 root
check "tunnel client env is 0600 root" mode_owner /etc/vantage/vantage-tunnel-client/env 600 root

# The test secret is: a "quoted" \ it's secret
check "the secret is escaped for systemd" \
  grep -qxF 'OIDC_CLIENT_SECRET="a \"quoted\" \\ it'"'"'s secret"' /etc/vantage/vantage-tunnel-client/env

# The proxy configuration is fixed.
check "the proxy listens on loopback only" grep -qxF 'VANTAGE_AUTHPROXY_LISTEN="127.0.0.1:8888"' /etc/vantage/vantage-auth-proxy/env
check "the tunnel client forwards to the proxy" grep -qxF 'PROXY_BIND_PORT="8888"' /etc/vantage/vantage-tunnel-client/env

for f in /etc/vantage/vantage-auth-proxy/env /etc/vantage/vantage-tunnel-client/env; do
  check "every line of $f is a comment or KEY=\"value\"" \
    bash -c "! grep -qvE '^(#.*|[A-Z][A-Z0-9_]*=\".*\")\$' $f"
done
check "first setting of the proxy env is on its own line" bash -c "sed -n 4p /etc/vantage/vantage-auth-proxy/env | grep -q '^VANTAGE_AUTHPROXY_CLUSTER='"
check "first setting of the client env is on its own line" bash -c "sed -n 2p /etc/vantage/vantage-tunnel-client/env | grep -q '^OIDC_CLIENT_ID='"

for name in vantage-auth-proxy vantage-tunnel-client; do
  check "the lock file has a line for $name" grep -Eq "^$name [^ ]+ [0-9a-f]{64}\$" /etc/vantage/artifacts.lock
  check "$name.service is enabled" systemctl is-enabled "$name.service"
  check "$name.service is running" systemctl is-active "$name.service"
done
check "no staging directory is left behind" bash -c '! ls -d /tmp/vantage-tunnel-* 2>/dev/null | grep -q .'

exit "$fail"
