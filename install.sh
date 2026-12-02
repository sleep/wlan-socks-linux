#!/bin/sh
set -eu

if [ "$(uname -s)" != Linux ] || [ ! -f /etc/debian_version ] || ! command -v apt-get >/dev/null; then
    echo 'This installer requires Debian, Ubuntu, or a Debian-based Linux distribution.' >&2
    exit 1
fi

if [ "$(id -u)" -ne 0 ]; then
    echo 'Run this installer with sudo ./install.sh.' >&2
    exit 1
fi

keyring=/etc/apt/keyrings/sagernet.asc
source_file=/etc/apt/sources.list.d/sagernet.sources

if [ ! -s "$keyring" ] || [ ! -s "$source_file" ]; then
    apt-get update
    apt-get install -y ca-certificates curl

    staging_dir=$(mktemp -d)
    trap 'rm -rf "$staging_dir"' EXIT

    if [ ! -s "$keyring" ]; then
        curl -fsSL https://sing-box.app/gpg.key -o "$staging_dir/sagernet.asc"
        install -d -m 0755 /etc/apt/keyrings
        install -m 0644 "$staging_dir/sagernet.asc" "$keyring"
    fi

    if [ ! -s "$source_file" ]; then
        cat >"$staging_dir/sagernet.sources" <<'EOF'
Types: deb
URIs: https://deb.sagernet.org/
Suites: *
Components: *
Signed-By: /etc/apt/keyrings/sagernet.asc
EOF
        install -m 0644 "$staging_dir/sagernet.sources" "$source_file"
    fi
fi

apt-get update

# The sing-box package calls systemd-sysusers during configuration.
if ! command -v systemd-sysusers >/dev/null; then
    apt-get install -y --no-remove systemd-standalone-sysusers
fi

apt-get install -y python3 iproute2 iw nftables hostapd dnsmasq-base ca-certificates sing-box wireguard-tools
