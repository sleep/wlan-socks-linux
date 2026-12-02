# SOCKS5 Wi-Fi hotspot for Linux

`wlan-socks` starts a 2.4 GHz WPA2 hotspot. Clients join normally and get an IPv4 address over DHCP. The gateway sends TCP through your SOCKS5 proxy and sends regular DNS queries to Cloudflare DNS-over-HTTPS through that same proxy. It blocks direct forwarding from the hotspot, including when the upstream proxy is unavailable. IPv6 and ICMP are blocked. Non-DNS UDP is rejected by default with ICMP port unreachable, so QUIC clients fall back to TCP immediately. Add `--udp` if your SOCKS5 server supports `UDP ASSOCIATE`.

With `--wireguard`, client IPv4 traffic is routed through a WireGuard tunnel to an exit you control instead of a SOCKS5 proxy. See [WireGuard mode](#wireguard-mode).

## Set up

On Debian, Ubuntu, or a Debian-based distribution, run this from the repository checkout to install all dependencies.

```sh
sudo ./install.sh
```

The installer configures the [official SagerNet APT repository](https://sing-box.sagernet.org/installation/package-manager/#repository-installation) for sing-box.

For a manual setup, install Python 3, `ip`, `iw`, `nft`, `hostapd`, `hostapd_cli`, `dnsmasq`, CA certificates, sing-box 1.12 or newer for SOCKS5 mode, and `wg` (wireguard-tools) for WireGuard mode.

For a wired uplink, connect the host to Ethernet and disconnect the hotspot’s Wi‑Fi adapter from any upstream network. For a Wi‑Fi uplink on the same radio, connect the host to a 2.4 GHz network first. The hotspot follows its channel. With two Wi‑Fi adapters, pass the disconnected adapter’s interface to `--wifi` and leave the other connected. The script creates a virtual AP interface named `wsap0` in all three cases.

Find the Wi‑Fi interface with `iw dev`. Replace `WIFI_INTERFACE` and `proxy.example.com` with your interface and SOCKS5 endpoint.

```sh
sudo ./wlan-socks --wifi WIFI_INTERFACE --ssid SOCKS-Test \
  --proxy-host proxy.example.com --proxy-port 1080
```

For an authenticated proxy, you can paste the endpoint and credentials together.

```sh
sudo ./wlan-socks --wifi WIFI_INTERFACE --ssid SOCKS-Test \
  --proxy 'hostname.com:10018:user:pass'
```

Put brackets around an IPv6 address in `--proxy`, for example `[2001:db8::1]:10018:user:pass`. The script prompts for the hotspot passphrase in either form. To keep the proxy password out of shell history and process arguments, use `--proxy-host` with `--proxy-user YOUR_USER` and enter the password at the prompt. An IP address for the proxy avoids a startup DNS lookup on the host. Use `./wlan-socks --help` for channel, country, and subnet options.

## WireGuard mode

A SOCKS5 proxy terminates each client TCP connection, so destinations see the proxy's TCP stack and a handshake RTT much shorter than the application RTT. In WireGuard mode the exit only translates addresses, so TCP runs end to end from the client. UDP, QUIC and ICMP work normally.

```sh
sudo ./wlan-socks --wifi WIFI_INTERFACE --ssid WG-Test --wireguard /etc/wlan-socks/exit.conf
```

The config uses the `wg-quick` format. The script uses its IPv4 `Address` entries, IPv4 `DNS` servers (default `1.1.1.1`) and `MTU` (default 1420). It ignores `Table` and `SaveConfig` and rejects `PreUp`, `PostUp`, `PreDown` and `PostDown`.

```ini
[Interface]
PrivateKey = CLIENT_PRIVATE_KEY
Address = 10.200.0.2/32
DNS = 10.200.0.1

[Peer]
PublicKey = SERVER_PUBLIC_KEY
Endpoint = exit.example.com:51820
AllowedIPs = 0.0.0.0/0
PersistentKeepalive = 25
```

Only hotspot clients use the tunnel, which the script creates as `wsw0`. The host's own traffic and the WireGuard handshake use the normal uplink. Clients are masqueraded behind the tunnel address, TCP MSS is clamped to the tunnel MTU, and the MTU is advertised over DHCP. If the tunnel goes down, client traffic is dropped rather than sent over the uplink. IPv4 forwarding is enabled while the hotspot runs and restored on exit. The exit must forward and masquerade traffic from the tunnel address.

## Test from a client

1. Join `SOCKS-Test` on a second device. Disable mobile data and any client VPN during the test so the device uses Wi‑Fi.
2. Open `https://api.ipify.org`, or run `curl --noproxy '*' --max-time 10 https://api.ipify.org`. Expect the SOCKS5 proxy's public egress IP. For a proxy without authentication, you can check the expected IP from the host with `curl --proxy socks5h://proxy.example.com:1080 https://api.ipify.org`.
3. To test that a proxy outage blocks internet access, stop the script with Ctrl+C and rerun it with an unreachable endpoint, such as `--proxy-host 127.0.0.1 --proxy-port 1` if that port is unused. Rejoin the hotspot. The client should still get a DHCP lease and its internet requests should fail.

Ctrl+C stops the hotspot and removes the temporary interfaces, the script's firewall rules, and its policy route. If the script is killed with `SIGKILL` or reports leftover state after a failed cleanup, reboot before retrying.

## Troubleshooting

- If your router uses the same Wi‑Fi name for both bands, you can pin the uplink profile to 2.4 GHz with NetworkManager. Run this from the host's local terminal because it reconnects Wi‑Fi. Replace `WIFI_INTERFACE` with the interface you pass to `--wifi`.

  ```sh
  wifi=WIFI_INTERFACE
  wifi_profile=$(nmcli --escape no -g GENERAL.CONNECTION device show "$wifi")
  sudo nmcli connection modify id "$wifi_profile" wifi.band bg &&
  sudo nmcli connection up id "$wifi_profile" ifname "$wifi"
  ```

  To allow either band again, set `wifi.band` to `""` and reconnect the profile.
- If `hostapd` cannot start on a shared radio, run `iw list` and check that `managed` and `AP` appear in the same valid interface combination. A channel marked `no IR` cannot be used to start a hotspot while that restriction is in effect.
- When UFW's IPv4 input rules are active, the script adds temporary exceptions for DHCP and intercepted proxy packets on `wsap0`. The hotspot's firewall still blocks direct forwarding. If you reload UFW, restart the hotspot to reapply those exceptions. Other host firewall rules can still block client traffic.
- In WireGuard mode, run `sudo wg show wsw0` while the hotspot is up. A recent handshake means the tunnel works. If there is none, check the keys, the endpoint, and that UDP reaches the exit.
- If the default `10.66.77.0/24` overlaps an existing route, choose an unused subnet with `--subnet`.
