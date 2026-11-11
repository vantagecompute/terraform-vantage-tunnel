#!/bin/bash
# vantage-tunnel-client: installed by its own systemd-setup, as v8x does.
# shellcheck disable=SC1091
. "$(dirname "$0")/lib.sh"

preflight
get_token

fetch_binary vantage-tunnel-client "$CLIENT_VERSION"
if [ "$NEEDS_INSTALL" = 1 ]; then
  say "installing vantage-tunnel-client"
  "$STAGED" systemd-setup
  CHANGED=1
fi
record_lock vantage-tunnel-client "$CLIENT_VERSION" "$SHA"

install_file "$HERE/vantage-tunnel-client.env" "$TUNNEL_CLIENT_DIR/env" 0600 root root

if [ -e /usr/lib/systemd/system/vantage-tunnel-client.path ]; then
  systemctl disable --now vantage-tunnel-client.path
fi

systemctl daemon-reload
systemctl enable vantage-tunnel-client.service
if [ "$CHANGED" = 1 ]; then
  systemctl restart vantage-tunnel-client.service
else
  systemctl start vantage-tunnel-client.service
fi
say "vantage-tunnel-client is installed"
