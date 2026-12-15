#!/bin/sh
# Build the Fadecandy server (fcserver) for the machine this runs on.
#
#   bin/build_fcserver.sh OUTPUT_FILE
#
# scanlime/fadecandy and the forks its submodules pointed at are gone from
# GitHub, so this builds sandinak/fadecandy with its three bundled libraries
# taken from their official upstreams:
#   libusbx       -> libusb/libusb v1.0.18 (libusbx merged back into libusb)
#   libwebsockets -> warmcat/libwebsockets at the commit fadecandy pinned
#   rapidjson     -> Tencent/rapidjson (master as of 2026; v1.1.0 doesn't
#                    build with GCC 14), plus files/fadecandy/
#                    rapidjson-1.1.patch (fadecandy used a patched 0.1x copy)
#
# Needs: git, make, a C/C++ compiler, python3 (as python).
set -eu

out=$(realpath -m "${1:?usage: $0 OUTPUT_FILE}")
here=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export GIT_TERMINAL_PROMPT=0

FADECANDY_REPO=${FADECANDY_REPO:-https://github.com/sandinak/fadecandy}
FADECANDY_REF=${FADECANDY_REF:-master}
LIBUSB_REF=v1.0.18
LWS_COMMIT=8028bdf25c2780ec4d931b195fea70e4e8269125
RAPIDJSON_COMMIT=297637bc0a0f00dc504dbc1a47ebdaa577f8ae19

git clone -q "$FADECANDY_REPO" "$work/fadecandy"
git -C "$work/fadecandy" checkout -q "$FADECANDY_REF"
server="$work/fadecandy/server"

rmdir "$server/libusbx" "$server/libwebsockets" "$server/rapidjson" 2>/dev/null || true
git clone -q --depth 1 --branch "$LIBUSB_REF" https://github.com/libusb/libusb "$server/libusbx"
touch "$server/libusbx/libusb/config.h"   # settings come from the Makefile's -D flags

git init -q "$server/libwebsockets"
git -C "$server/libwebsockets" fetch -q --depth 1 https://github.com/warmcat/libwebsockets "$LWS_COMMIT"
git -C "$server/libwebsockets" checkout -q FETCH_HEAD

git init -q "$work/rapidjson"
git -C "$work/rapidjson" fetch -q --depth 1 https://github.com/Tencent/rapidjson "$RAPIDJSON_COMMIT"
git -C "$work/rapidjson" checkout -q FETCH_HEAD
cp -r "$work/rapidjson/include/rapidjson" "$server/rapidjson"

git -C "$work/fadecandy" apply "$here/files/fadecandy/rapidjson-1.1.patch"

# SUBMODULES_TARGETS= : the libraries are already in place
make -C "$server" SUBMODULES_TARGETS= -j"$(nproc)"

mkdir -p "$(dirname "$out")"
cp "$server/fcserver" "$out"
echo "$FADECANDY_REPO $(git -C "$work/fadecandy" rev-parse HEAD)" > "$out.source"
echo "built $out"
