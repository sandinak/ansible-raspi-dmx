# ansible-raspi-dmx
Ansible Playbooks to build out Raspi config for DMX stuff

- requires sshpass to get to the raspi unless you preconfigure with an ssh key.

## Notes
- Right now this requires a Mac environment for the SD card builder.
- Targets Raspberry Pi OS Trixie (November 2025 images) and newer, with a current Ansible.

## Operation
1. Need a base installation of Python and virtualenv ( ''' brew install python pyenv-virtualenv ''' )
2. clone this repo into a directory ```git clone https://github.com/sandinak/ansible-raspi-dmx```
3. ```cd ansible-raspi-dmx```
4. Run ```. sourceme <inventory>``` (for example ```. sourceme show```). This
runs ```make``` to build the virtualenv the first time, activates it, points
```ANSIBLE_INVENTORY``` at ```inventory/global``` plus ```inventory/<inventory>```,
and sets up the vault password lookup through pass(1). With no argument it uses
the ```home``` inventory.
5. Edit ```inventory/<inventory>/<inventory>.yml``` to match your hosting setup
6. use ansible-playbook to configure your host(s)
```
# everything: base raspi config, step controllers and the followspot
ansible-playbook playbooks/build/all.yml

# or one piece at a time
ansible-playbook playbooks/build/raspi.yml
ansible-playbook playbooks/build/steps.yml
ansible-playbook playbooks/build/sceptre.yml
ansible-playbook playbooks/build/ir_towers.yml
ansible-playbook playbooks/build/dmx_followspot.yml
```

## Building SD cards
The SD builder downloads the latest Raspberry Pi OS Lite, burns it to the SD
card in your Mac's reader and writes cloud-init files to the boot partition,
so the Pi boots with the `pi` user, your SSH key, SSH turned on and wifi set
up. Current Raspberry Pi OS has no default `pi`/`raspberry` login and ignores
the old `ssh` and `wpa_supplicant.conf` boot files, so this replaces them.

Needs `xz` (`brew install xz`) and an SSH key in `~/.ssh/id_ed25519.pub` or
`~/.ssh/id_rsa.pub`. Insert one card, then:
```
. sourceme show
ansible-playbook playbooks/sd_builder.yml -K -e sd_host=cs-2
```
Run it again for each card. Useful options (`-e name=value`):
- `sd_host`: a step or fixture name from the inventory (e.g. `cs-2`, `sceptre-1`,
  `at1-ir`). The card boots with that hostname, the host's `ipaddress` on
  eth0 (LIGHTS network) and its `wifi_ipaddress` on the CONTROL wifi. The two
  are separate networks, so ARP and routes can't flip between them; the
  default route is on CONTROL. A Pi keeps its position on both: cs-2 is .70
  on LIGHTS and .70 on `control_network` (see
  `inventory/global/group_vars/all/addressing.yml`). Until `control_network`
  is set, wifi uses DHCP. There is no bond. Hosts with `fcserver_config` (steps) also
  get the Fadecandy server and OLA installed, configured and started on first
  boot.
  The host's `config_txt` lines (plus `global.config_txt`) are added to the
  card's `config.txt`, so overlays such as the IR towers' `gpio-ir-tx` are
  live on first boot.
- `sd_hostname`: just a hostname, for a Pi that isn't in the inventory (DHCP)
- `sd_disk`: the disk to burn, e.g. `disk4`, when more than one external disk is attached
- `sd_image_path`: burn an image you already have instead of downloading
- `raspios_image_url`: defaults to the 64-bit Lite image (Pi 3, 4, 5, Zero 2 W).
  Use `https://downloads.raspberrypi.com/raspios_lite_armhf_latest` for older Pis.

Downloads are kept in `~/Documents/Images`. The login password comes from
`default_password_encrypted` (key-only login if unset).

Wifi joins `control_ssid` (CONTROL in the show inventory) with
`wifi_control_psk`, or `wifi_ssid`/`wifi_password` where no control network
is set (home). Add the CONTROL password to the show secrets, vaulted, e.g.
from a Mac that knows the network:
```
security find-generic-password -D "AirPort network password" -a CONTROL -w \
  | tr -d '\n' | ansible-vault encrypt_string --stdin-name wifi_control_psk \
  >> inventory/show/group_vars/all/secrets.yml
```
Set `control_network` (and `control_gateway` if the router isn't the first
address) in `inventory/show/show.yml` to give wifi static addresses.

Once the Pis are on the network, provision them:
```
ansible-playbook playbooks/build/raspi.yml -l cs-2
ansible-playbook playbooks/build/steps.yml -l cs-2
```
`raspi.yml` needs internet on the Pi. `steps.yml` doesn't on a card-built step,
and is only needed to change its config later.
`raspi.yml` turns off cloud-init after first boot. Networking stays with
NetworkManager as set up on the card.

### OLA on the card
Step cards also carry OLA, its config and the patch: Art-Net in to the
Fadecandy for each name in `ola_step_universes`, and the first universe to
any FTDI DMX dongle. The Pi installs it on first boot with no internet, so a
step works without running `steps.yml`. The log is
`/var/log/cloud-init-output.log` on the Pi.

The packages (`ola-debs-arm64.tar`, `ola-debs-armhf.tar`) are packed by
`.github/workflows/ola-debs.yml` and published on this repo's `ola-debs`
release; the builder downloads them to `~/Documents/Images` once and reuses
them. Delete the cached file to get newer ones.

olad waits for the Pi's LIGHTS address before it starts, because Art-Net
doesn't recover if the network comes up later. With no LIGHTS cable,
`systemctl status olad` stays at `activating`. A dongle plugged in while the
Pi is running is picked up by `sudo systemctl restart olad`.

### Fadecandy on the card
The SD builder copies a prebuilt fcserver onto step cards, with its config
and service, and the Pi installs and starts it on first boot with no
internet needed. The binaries (`fcserver-arm64`, `fcserver-armhf`) are built
on Debian Trixie by `.github/workflows/fcserver.yml` and published on this
repo's [`fcserver` release](https://github.com/sandinak/ansible-raspi-dmx/releases/tag/fcserver);
the builder downloads them to `~/Documents/Images` once and reuses them.
`steps.yml` installs the same binary on Pis set up any other way.

`bin/build_fcserver.sh` does the build. Upstream `scanlime/fadecandy` and
the repos its submodules pointed at are gone from GitHub, so it builds
`sandinak/fadecandy` with libusb, libwebsockets and rapidjson from their
official upstreams, plus a small patch for the newer rapidjson API
(`files/fadecandy/rapidjson-1.1.patch`). Re-run the workflow from the Actions
tab to rebuild.

## IR blaster towers
The towers that fire the candles' IR remote from Art-Net run
[ir-artnet-controller](https://github.com/sandinak/ir-artnet-controller),
vendored here as the submodule `external/ir-artnet-controller`. Fetch it once
(and after pulling a new pin) with:
```
git submodule update --init
```
Towers are the `ir_towers` group in `inventory/show/show.yml` (Art-Net node
block: 172.18.2.32/27 on LIGHTS, same positions on CONTROL 172.18.1.0/24). Each needs `ir_artnet_universe`, matching its QLC+
output universe. The cue map is `ir_artnet_channels`; the default in
`roles/ir_artnet_tower/defaults/main.yml` matches qlcconsole's **Generic >
IR Candle Remote** (ch1 Select, ch2 Window: how long to resend, in tenths of a
second, 255 = constantly). Build a card:
```
ansible-playbook playbooks/sd_builder.yml -K -e sd_host=at1-ir
```
The card carries the daemon, its config and the IR codes, and installs them on
first boot with no internet, so the tower works without another playbook. The
log is `/var/log/cloud-init-output.log` on the Pi; check it with
`systemctl status ir-artnet`. To change a running tower later:
```
ansible-playbook playbooks/build/ir_towers.yml -l at1-ir   # needs internet on the Pi
```

**Check each tower's LED driver.** If it inverts the signal (tower 1's
prototype has a 2N3904 level shifter that does), set
`ir_artnet_active_low: true` on that host in `inventory/show/show.yml` before
burning. It adds `invert=1` to the `gpio-ir-tx` overlay. Set wrong, the
emitters are on when they should be off. A direct AO3400A driver needs `false`,
the default.

`ir_towers.yml` first renders each tower's config and loads it with the
daemon on your machine, so a cue that names a missing IR code fails before
any tower is touched. It installs the daemon in a venv under `/opt/ir-artnet`
as the `ir-artnet` service. Cards built with `sd_host` already have the
`gpio-ir-tx` overlay; for any other Pi add `-e ir_artnet_allow_reboot=true`
the first time so `/dev/lirc0` appears.

To move to a newer daemon:
```
git -C external/ir-artnet-controller pull origin main
git add external/ir-artnet-controller
```

## Checks
Every pull request runs ```ansible-playbook --syntax-check``` on all playbooks
against the ```home``` and ```show``` inventories (see
```.github/workflows/syntax-check.yml```). To run the same check locally:
```
ANSIBLE_INVENTORY=inventory/global,inventory/show \
  ansible-playbook --syntax-check playbooks/build/all.yml
```

## Configuration
This configuration is setup for our current tour.  I'll make a more generic 
version of this moving forward and gilt in the work needed.  For now, you 
will want to setup groups thus:

- dmx_controllers - put any hosts in ths group will be setup to use the 
  https://www.bitwizard.nl/shop/DMX-interface-for-Raspberry-pi. 
  
- steps are setup to use raspi -> fadecandy controllers, where each step is 4 U 
  big

