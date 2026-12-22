#!/bin/sh
# Installs OLA and this node's OLA config from the boot partition, without
# internet. The SD builder copies it there and cloud-init runs it on first
# boot. Safe to run again: sudo sh /boot/firmware/ola/install-ola.sh
set -eu
src=$(cd "$(dirname "$0")" && pwd)

debs=$(mktemp -d)
policy=/usr/sbin/policy-rc.d
trap 'rm -rf "$debs"; rm -f "$policy"' EXIT
chmod 755 "$debs"
tar -C "$debs" -xf "$src"/ola-debs.tar

# don't let the package start olad before its config is in place
printf '#!/bin/sh\nexit 101\n' > "$policy"
chmod 755 "$policy"
DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends "$debs"/*.deb
rm -f "$policy"

systemctl stop olad || true
install -m 0755 "$src/ola-prestart" /usr/local/sbin/ola-prestart
install -m 0644 "$src/olad.service" /etc/systemd/system/olad.service
install -d -o olad /etc/ola
install -o olad -m 0664 "$src"/etc/*.conf /etc/ola/

systemctl daemon-reload
systemctl enable olad
# olad waits for the LIGHTS cable; don't hold up the rest of the boot for it
systemctl start --no-block olad
echo "ola installed"
