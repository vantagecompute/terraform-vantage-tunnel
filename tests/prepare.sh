#!/bin/bash
# Start the stub CDN on a bare Ubuntu 26.04 VM. Test use only. Run as root on
# the VM, with stub_cdn.py next to this file:
#   scp tests/stub_cdn.py tests/prepare.sh user@vm: && ssh user@vm 'sudo bash prepare.sh'
set -euo pipefail

install -m 0755 "$(dirname "$0")/stub_cdn.py" /usr/local/bin/stub_cdn.py
cat >/etc/systemd/system/stub-cdn.service <<'UNIT'
[Unit]
Description=Stub Vantage artifact CDN
[Service]
ExecStart=/usr/bin/python3 /usr/local/bin/stub_cdn.py 8099
Restart=always
[Install]
WantedBy=multi-user.target
UNIT
systemctl daemon-reload
systemctl enable --now stub-cdn.service
