#!/bin/bash
# One-time setup of aero-net on aerov.   sudo bash <jsk_aero_startup>/aero_net/aero-net-install.sh
# - /usr/local/bin/aero-net -> <this dir>/aero-net
# - roscore / jsk-aero-startup: use the unit files in <this dir>
#   (ROS over tailscale: ROS_IP = this robot's tailscale address) and enable them
# - /etc/hosts: aerov -> tailscale address (other aerov lines except 127.0.1.1 are commented out)
# Does NOT touch the network or start/stop any service.
set -e
[ "$(id -u)" = 0 ] || { echo "run with sudo"; exit 1; }
PROF=$(cd "$(dirname "$(readlink -f "$0")")" && pwd)
UNITS="roscore.service jsk-aero-startup.service"
[ -x $PROF/aero-net ] || { echo "missing $PROF/aero-net"; exit 1; }
for u in $UNITS; do [ -f $PROF/$u ] || { echo "missing $PROF/$u"; exit 1; }; done

TS_IP=$(tailscale ip -4 2>/dev/null | head -1)
[[ $TS_IP =~ ^100\.[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "tailscale address not found (is tailscale up?)"; exit 1; }
for u in $UNITS; do
  grep -q "export ROS_IP=$TS_IP " $PROF/$u || { echo "$PROF/$u does not use ROS_IP=$TS_IP"; exit 1; }
done

for u in $UNITS; do
  f=/etc/systemd/system/$u
  if [ -e $f ] && [ ! -L $f ]; then
    echo "$f is a regular file. Remove it first:"
    echo "  sudo systemctl disable $u && sudo rm $f && sudo systemctl daemon-reload"
    exit 1
  fi
  # linked from another place (e.g. the old ~/aero-net-setup): unlink it first
  if [ -L $f ] && [ "$(readlink -f $f)" != "$PROF/$u" ]; then
    systemctl disable $u
  fi
done

# /etc/hosts: first active "<ip> aerov" line (not 127.0.1.1) -> "$TS_IP aerov", others commented out
tmp=$(mktemp)
awk -v ip="$TS_IP" '
  /^[0-9]/ && $2 == "aerov" && $1 != "127.0.1.1" {
    if (!done) { print ip " aerov"; done = 1 } else if ($1 != ip) { print "# " $0 }
    next
  }
  { print }
  END { if (!done) print ip " aerov" }' /etc/hosts > $tmp
cat $tmp > /etc/hosts; rm -f $tmp

ln -sfn $PROF/aero-net /usr/local/bin/aero-net
systemctl enable $PROF/roscore.service $PROF/jsk-aero-startup.service

echo
ls -l /usr/local/bin/aero-net
for u in $UNITS; do
  echo "$u: $(systemctl is-enabled $u) ($(systemctl show -p FragmentPath --value $u))"
done
echo "hosts: $(grep -E '^[0-9].*[[:space:]]aerov' /etc/hosts | tr '\n' '|')"
