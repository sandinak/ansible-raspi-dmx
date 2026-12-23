#!/bin/sh
# Write an IR tower's card files to a scratch folder and run their first-boot
# installer in a Raspberry Pi OS container with no network. Used by
# .github/workflows/ir-card.yml. Overwrites the vaulted secrets with dummies,
# so run it in a throwaway checkout.
#
#   bin/test_ir_card.sh at1-ir pios:lite
set -eu
host=$1
image=$2
cd "$(dirname "$0")/.."
[ -n "${CI:-}" ] || { echo "run this in CI: it replaces the secrets files" >&2; exit 1; }

for f in $(grep -rl ANSIBLE_VAULT inventory); do
  printf 'wifi_control_psk: dummy\n' > "$f"
done
work=$(mktemp -d)
boot=$work/boot
mkdir "$boot"
echo 'instance-id: test' > "$boot/meta-data"
: > "$boot/config.txt"
echo 'ssh-ed25519 AAAAtest test' > "$work/key.pub"

# The real builder: its packing play, then the cloud-init role. Downloading and
# burning are left out, since those need a Mac and a card.
export ANSIBLE_INVENTORY=inventory/global,inventory/show
play=playbooks/.test_ir_card.yml
trap 'rm -f "$play"' EXIT
sed '/^- name: burn and preseed/,$d' playbooks/sd_builder.yml > "$play"
cat >> "$play" <<'PLAY'
- name: preseed the scratch folder
  hosts: sd_builder
  gather_facts: yes
  roles:
    - sd_builder/cloud_init
PLAY
ansible-playbook "$play" \
  -e sd_host="$host" -e sd_mountpoint="$boot" \
  -e raspi_ssh_pubkey_file="$work/key.pub" \
  -e ansible_python_interpreter="$(command -v python3)"

grep -q '^dtoverlay=gpio-ir-tx' "$boot/config.txt"
grep -q 'ir-artnet/install-ir.sh' "$boot/user-data"

# There is no systemd in the container, so systemctl and udevadm only log.
# Then start the unit's own command as its own user and look for the socket.
docker run --rm -i --network none -v "$boot:/boot/firmware:ro" "$image" /bin/bash -eu <<'IN'
for c in systemctl udevadm; do
  printf '#!/bin/sh\necho "%s $*"\n' "$c" > /usr/local/sbin/$c
  chmod 755 /usr/local/sbin/$c
done
id pi >/dev/null 2>&1 || useradd -m pi
export PATH=/usr/local/sbin:$PATH
sh /boot/firmware/ir-artnet/install-ir.sh
sh /boot/firmware/ir-artnet/install-ir.sh      # safe to run twice
id -nG pi | grep -qw video
cmd=$(sed -n 's/^ExecStart=//p' /etc/systemd/system/ir-artnet.service)
cd /opt/ir-artnet
runuser -u pi -- $cmd > /tmp/log 2>&1 &
sleep 5
cat /tmp/log
ss -lun | grep -q ':6454 ' && echo "listening for Art-Net"
IN
