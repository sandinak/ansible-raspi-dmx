#!/bin/sh
# Download the ola package and the libraries it needs that a fresh Raspberry
# Pi OS Lite image doesn't have, and pack them for the SD builder, so a new
# card installs OLA without internet. Runs on Debian Trixie, as root, for that
# machine's architecture; apt checks every package's signature and hash.
#
#   bin/fetch_ola_debs.sh out/ola-debs-arm64.tar
#
# See .github/workflows/ola-debs.yml. If a new image drops one of the other
# libraries ola uses, first boot fails with apt naming it: add it here.
set -eu

out=$1
packages="
  ola libola1t64
  libprotobuf32t64 libmicrohttpd12t64 liblo7 libavahi-client3
  libjs-jquery libjs-bootstrap libjs-angularjs fonts-glyphicons-halflings
"

mkdir -p "$(dirname "$out")"
out=$(cd "$(dirname "$out")" && pwd)/$(basename "$out")
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
chmod 755 "$tmp"
apt-get update -qq
# shellcheck disable=SC2086
(cd "$tmp" && apt-get download -qq $packages)
ls -l "$tmp"
tar -C "$tmp" --owner=0 --group=0 -cf "$out" .
