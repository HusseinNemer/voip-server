#!/bin/bash
set -e

echo "== 1. Drop counter BEFORE (write this down):"
nstat -az UdpRcvbufErrors

echo
echo "== 2. Write the new kernel setting file:"
sudo tee /etc/sysctl.d/90-lab7-rtpengine.conf <<'EOF'
net.core.rmem_default = 2097152
net.core.rmem_max = 4194304
EOF

echo
echo "== 3. Apply it now (no reboot needed):"
sudo sysctl -p /etc/sysctl.d/90-lab7-rtpengine.conf

echo
echo "== 4. Restart RTPengine so its sockets use the new size:"
sudo systemctl restart rtpengine-daemon
systemctl is-active rtpengine-daemon

echo
echo "== 5. Check:"
sysctl net.core.rmem_default
sudo ss -ulpn | grep 2223
