#!/bin/bash
# vantage-auth-proxy: installed by its own systemd-setup, as v8x does. Its
# configuration is fixed (see main.tf and the settings template).
# shellcheck disable=SC1091
. "$(dirname "$0")/lib.sh"

preflight
get_token

fetch_binary vantage-auth-proxy "$AUTH_PROXY_VERSION"
if [ "$NEEDS_INSTALL" = 1 ]; then
  say "installing vantage-auth-proxy"
  "$STAGED" systemd-setup
  CHANGED=1
fi
record_lock vantage-auth-proxy "$AUTH_PROXY_VERSION" "$SHA"

install_file "$HERE/vantage-auth-proxy.env" "$AUTH_PROXY_DIR/env" 0600 root root

# The image enables a .path unit next to this service. Once the service is
# installed by its own systemd-setup, the enabled service alone starts it.
if [ -e /usr/lib/systemd/system/vantage-auth-proxy.path ]; then
  systemctl disable --now vantage-auth-proxy.path
fi

systemctl daemon-reload
systemctl enable vantage-auth-proxy.service
if [ "$CHANGED" = 1 ]; then
  systemctl restart vantage-auth-proxy.service
else
  systemctl start vantage-auth-proxy.service
fi
say "vantage-auth-proxy is installed"
