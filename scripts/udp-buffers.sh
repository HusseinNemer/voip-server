# Lab 7 - fix video freeze: bigger UDP receive buffers for RTPengine
# Run on the VM:  bash /tmp/udp-buffers.sh

echo "== 1. Drop counter BEFORE (write this down):"
nstat -az UdpRcvbufErrors

echo
echo "== 2. Write the new kernel setting file:"
sudo tee /etc/sysctl.d/90-lab7-rtpengine.conf <<'EOF'
# Lab 7: bigger UDP receive buffers so RTPengine does not drop video bursts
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
