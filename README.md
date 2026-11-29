# SOCKS5 Wi-Fi hotspot for Linux

`wlan-socks` starts a 2.4 GHz WPA2 hotspot. Clients join normally and get an IPv4 address over DHCP. The gateway sends TCP through your SOCKS5 proxy and sends regular DNS queries to Cloudflare DNS-over-HTTPS through that same proxy. It blocks direct forwarding from the hotspot, including when the upstream proxy is unavailable. IPv6 and ICMP are blocked. Non-DNS UDP is blocked by default. Add `--udp` if your SOCKS5 server supports `UDP ASSOCIATE`.

## Set up

On Debian, Ubuntu, or a Debian-based distribution, run this from the repository checkout to install all dependencies.

```sh
sudo ./install.sh
```

The installer configures the [official SagerNet APT repository](https://sing-box.sagernet.org/installation/package-manager/#repository-installation) for sing-box.

For a manual setup, install Python 3, `ip`, `iw`, `nft`, `hostapd`, `hostapd_cli`, `dnsmasq`, CA certificates, and sing-box 1.12 or newer.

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

## Test from a client

1. Join `SOCKS-Test` on a second device. Disable mobile data and any client VPN during the test so the device uses Wi‑Fi.
2. Open `https://api.ipify.org`, or run `curl --noproxy '*' --max-time 10 https://api.ipify.org`. Expect the SOCKS5 proxy's public egress IP. For a proxy without authentication, you can check the expected IP from the host with `curl --proxy socks5h://proxy.example.com:1080 https://api.ipify.org`.
3. To test that a proxy outage blocks internet access, stop the script with Ctrl+C and rerun it with an unreachable endpoint, such as `--proxy-host 127.0.0.1 --proxy-port 1` if that port is unused. Rejoin the hotspot. The client should still get a DHCP lease and its internet requests should fail.

Ctrl+C stops the hotspot and removes the temporary interface, the script's firewall rules, and its policy route. If the script is killed with `SIGKILL` or reports leftover state after a failed cleanup, reboot before retrying.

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
- If the default `10.66.77.0/24` overlaps an existing route, choose an unused subnet with `--subnet`.
