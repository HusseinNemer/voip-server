#!/bin/bash
# change-server-ip.sh - move the Lab 7 server (Kamailio + RTPengine + nginx) to a new IP address.
# Usage:  sudo change-server-ip NEW_IP GATEWAY [--now]
#   NEW_IP   new address of this VM, e.g. 192.168.1.20 (network is taken as NEW_IP/24)
#   GATEWAY  the router / hotspot phone address, e.g. 192.168.1.1
#   --now    switch the network card at once and restart the services
#            (without it: everything is prepared and takes effect at the next reboot)
# Every changed file is backed up as <file>.orig-<time> and a diff is printed.
set -euo pipefail

NEW_IP="${1:?usage: change-server-ip NEW_IP GATEWAY [--now]}"
GW="${2:?usage: change-server-ip NEW_IP GATEWAY [--now]}"
NOW="${3:-}"
[[ $EUID -eq 0 ]] || { echo "run with sudo"; exit 1; }
valid() { [[ $1 =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]]; }
valid "$NEW_IP" && valid "$GW" || { echo "not an IPv4 address"; exit 1; }

OLD_IP=$(sed -n 's/^SIP_DOMAIN=//p' /etc/kamailio/kamctlrc)
valid "$OLD_IP" || { echo "cannot read old IP from kamctlrc"; exit 1; }
NEW_NET="${NEW_IP%.*}.0/24"
STAMP=$(date +%Y%m%d-%H%M%S)
CON=netplan-ens33
echo "== Moving lab server: $OLD_IP -> $NEW_IP (net $NEW_NET, gateway $GW)"
[[ "$OLD_IP" == "$NEW_IP" ]] && echo "   (same IP: only network/firewall/cert are refreshed)"

backup() { cp -a "$1" "$1.orig-$STAMP"; }
showdiff() { echo "--- diff $1"; diff -u "$1.orig-$STAMP" "$1" || true; }

# 1. text config files: replace the old IP everywhere in them
OLD_RE="${OLD_IP//./\\.}"
for f in /etc/kamailio/kamailio.cfg /etc/kamailio/kamctlrc \
         /etc/rtpengine/rtpengine.conf /var/www/html/index.html; do
  backup "$f"
  sed -i "s/\b$OLD_RE\b/$NEW_IP/g" "$f"
  showdiff "$f"
done
kamailio -c -f /etc/kamailio/kamailio.cfg >/dev/null 2>&1 && echo "kamailio -c: config OK" \
  || { echo "kamailio -c FAILED"; exit 1; }

# 2. SIP users: the domain is part of the digest (realm), so update it and the ha1 hashes.
#    Old registrations (location table) point to the old address, so they are cleared.
mysqldump kamailio subscriber location > "/root/kamailio-users-$STAMP.sql"
echo "database backup: /root/kamailio-users-$STAMP.sql"
mysql kamailio -e "
  UPDATE subscriber SET domain='$NEW_IP',
    ha1=MD5(CONCAT(username,':','$NEW_IP',':',password)),
    ha1b=MD5(CONCAT(username,'@','$NEW_IP',':','$NEW_IP',':',password))
  WHERE domain='$OLD_IP';
  DELETE FROM location;
  SELECT username, domain, ha1 FROM subscriber;"

# 3. certificate: browsers check that the IP is in subjectAltName
K=/etc/kamailio/kamailio-selfsigned.key; P=/etc/kamailio/kamailio-selfsigned.pem
backup "$K"; backup "$P"
openssl req -x509 -newkey rsa:2048 -nodes -days 365 -keyout "$K" -out "$P" \
  -subj "/CN=$NEW_IP" -addext "subjectAltName=IP:$NEW_IP" 2>/dev/null
chown root:kamailio "$K"; chmod 640 "$K"; chmod 644 "$P"
openssl x509 -in "$P" -noout -subject -ext subjectAltName

# 4. firewall: same 6 rules, only from the new local network (old rules are kept)
for r in "22 proto tcp" "443 proto tcp" "5060" "5066 proto tcp" "7443 proto tcp" "30000:40000 proto udp"; do
  ufw allow from "$NEW_NET" to any port $r >/dev/null
done
ufw status | grep -F "$NEW_NET" || true

# 5. network card (NetworkManager profile behind netplan)
nmcli con modify "$CON" ipv4.method manual ipv4.addresses "$NEW_IP/24" \
  ipv4.gateway "$GW" ipv4.dns "$GW 8.8.8.8"
echo "network profile $CON set to $NEW_IP/24 gw $GW"

if [[ "$NOW" == "--now" ]]; then
  nmcli con up "$CON" >/dev/null
  systemctl restart rtpengine-daemon kamailio nginx
  systemctl is-active mysql rtpengine-daemon kamailio nginx | paste -sd' '
  echo "== Done. Open https://$NEW_IP:7443 once (accept), then https://$NEW_IP"
else
  echo "== Prepared. Reboot (sudo reboot) to switch to $NEW_IP."
fi
