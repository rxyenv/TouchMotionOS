# Wi-Fi onboarding

The launcher reads actual adapters, scan results, signal strength, and connection
status through `tomoro-net`. That utility uses sysfs/getifaddrs, iw, and
wpa_supplicant. No demo SSIDs or simulated successful connections are supplied.

Setup supports open and WPA/WPA2 personal networks. Enterprise, WEP, and networks
without a supported PSK mode are shown as unavailable for this setup flow.
The controller keyboard includes letters, digits, spaces, and ASCII punctuation;
the same keyboard is available in the first-run Settings password dialog.

After association, onboarding waits for an IPv4 address on the selected adapter
and SSID. The page polls status every three seconds, removes stale connection
indicators, and rechecks status before Continue. A connected Ethernet interface
also permits continuing. An address verifies local network configuration; this
does not assert Internet reachability. Without an adapter or address, setup shows
the actual condition and does not offer Continue. The pager's forward arrow does
not bypass the language/Wi-Fi setup actions.

The kiosk service PATH explicitly contains the platform package. Wi-Fi control
requires the appliance's enabled wpa_supplicant service and control-socket group
membership, configured in `os/modules/kiosk/default.nix`. Successful joins call
`save_config`; failed joins leave existing credentials intact and attempt to
restore the prior connection. Saved OS Wi-Fi configuration survives normal
reboots; persistence across A/B root-slot updates requires the separate shared
state work described in the repository analysis.

## Validation

Run on a development machine with the toolchains installed:

```sh
cd platform
cargo test --workspace
```

```sh
cd launcher
flutter analyze
flutter test
```

The regression tests cover delayed addresses, open-network joins, password
submission/errors, Ethernet-only setup, disconnection, service failure, SSID
escaping, saved-config failure, and preservation of an existing network.

On an appliance, verify an actual WPA2 join, wrong-password recovery, router DHCP,
disconnect/reconnect, and a reboot retaining the network. Inspect using:

```sh
tomoro-net status
tomoro-net scan wlan0
journalctl -u cage-tty1 -u wpa_supplicant -b
```

Replace `wlan0` with the name reported by status. The standard QEMU VM provides
Ethernet and disables Wi-Fi, so real scanning/joining needs hardware or a passed
through adapter. Flutter and Rust are unavailable in the editing environment;
the added regression tests and hardware behavior remain unexecuted there.
