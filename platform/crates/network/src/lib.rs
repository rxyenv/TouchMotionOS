//! Detects network interfaces on the appliance by walking `/sys/class/net`.
//!
//! Classification: an interface with a `wireless/` sysfs directory is wifi;
//! otherwise ARPHRD_ETHER (`type == 1`) is ethernet. Loopback and virtual
//! interfaces without a device backing are ignored.

use std::ffi::CStr;
use std::fs;
use std::path::Path;
use std::process::Command;

use serde::Serialize;

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize)]
#[serde(rename_all = "lowercase")]
pub enum Kind {
    Ethernet,
    Wifi,
}

#[derive(Debug, Clone, Serialize, PartialEq)]
pub struct Interface {
    pub name: String,
    pub kind: Kind,
    /// Administratively up (IFF_UP via operstate/flags).
    pub up: bool,
    /// Physical link detected (cable plugged / associated to AP).
    pub carrier: bool,
    pub ipv4: Vec<String>,
    pub ipv6: Vec<String>,
    pub mac: Option<String>,
    /// Wifi only; best effort via `iw`, None when unavailable.
    pub ssid: Option<String>,
    /// Wifi only; dBm from /proc/net/wireless.
    pub signal_dbm: Option<i32>,
}

#[derive(Debug, Clone, Serialize, PartialEq)]
pub struct Status {
    pub interfaces: Vec<Interface>,
    /// True when at least one interface has carrier and an IPv4 address.
    pub online: bool,
}

pub fn status() -> Status {
    let mut interfaces = detect_interfaces();
    let addrs = if_addresses();
    for iface in &mut interfaces {
        if let Some((v4, v6)) = addrs.iter().find(|(name, _)| name == &iface.name).map(|(_, a)| a) {
            iface.ipv4 = v4.clone();
            iface.ipv6 = v6.clone();
        }
        if iface.kind == Kind::Wifi {
            iface.signal_dbm = wireless_signal(&iface.name);
            iface.ssid = wifi_ssid(&iface.name);
        }
    }
    let online = interfaces.iter().any(|i| i.carrier && !i.ipv4.is_empty());
    Status { interfaces, online }
}

fn detect_interfaces() -> Vec<Interface> {
    let mut out = Vec::new();
    let Ok(entries) = fs::read_dir("/sys/class/net") else {
        return out;
    };
    for entry in entries.flatten() {
        let name = entry.file_name().to_string_lossy().into_owned();
        let base = entry.path();
        let kind = if base.join("wireless").is_dir() {
            Kind::Wifi
        } else if read_trim(&base.join("type")).as_deref() == Some("1")
            && base.join("device").exists()
        {
            Kind::Ethernet
        } else {
            continue; // loopback, bridges, tunnels, etc.
        };
        let operstate = read_trim(&base.join("operstate")).unwrap_or_default();
        // carrier reads fail with EINVAL while the interface is down.
        let carrier = read_trim(&base.join("carrier")).as_deref() == Some("1");
        out.push(Interface {
            name,
            kind,
            up: operstate != "down",
            carrier,
            ipv4: Vec::new(),
            ipv6: Vec::new(),
            mac: read_trim(&base.join("address")),
            ssid: None,
            signal_dbm: None,
        });
    }
    out.sort_by(|a, b| a.name.cmp(&b.name));
    out
}

fn read_trim(path: &Path) -> Option<String> {
    fs::read_to_string(path).ok().map(|s| s.trim().to_string())
}

type AddrsByIface = Vec<(String, (Vec<String>, Vec<String>))>;

/// IPv4/IPv6 addresses per interface via getifaddrs(3).
fn if_addresses() -> AddrsByIface {
    let mut out: AddrsByIface = Vec::new();
    unsafe {
        let mut ifap: *mut libc::ifaddrs = std::ptr::null_mut();
        if libc::getifaddrs(&mut ifap) != 0 {
            return out;
        }
        let mut cur = ifap;
        while !cur.is_null() {
            let ifa = &*cur;
            cur = ifa.ifa_next;
            if ifa.ifa_addr.is_null() {
                continue;
            }
            let name = CStr::from_ptr(ifa.ifa_name).to_string_lossy().into_owned();
            let family = (*ifa.ifa_addr).sa_family as i32;
            let addr = match family {
                libc::AF_INET => {
                    let sa = &*(ifa.ifa_addr as *const libc::sockaddr_in);
                    Some((
                        std::net::Ipv4Addr::from(u32::from_be(sa.sin_addr.s_addr)).to_string(),
                        true,
                    ))
                }
                libc::AF_INET6 => {
                    let sa = &*(ifa.ifa_addr as *const libc::sockaddr_in6);
                    Some((std::net::Ipv6Addr::from(sa.sin6_addr.s6_addr).to_string(), false))
                }
                _ => None,
            };
            if let Some((ip, is_v4)) = addr {
                let slot = match out.iter_mut().find(|(n, _)| n == &name) {
                    Some((_, a)) => a,
                    None => {
                        out.push((name, (Vec::new(), Vec::new())));
                        &mut out.last_mut().unwrap().1
                    }
                };
                if is_v4 {
                    slot.0.push(ip);
                } else {
                    slot.1.push(ip);
                }
            }
        }
        libc::freeifaddrs(ifap);
    }
    out
}

/// Signal level in dBm from /proc/net/wireless, e.g. line
/// `wlan0: 0000   54.  -56.  -256        0 ...`
fn wireless_signal(iface: &str) -> Option<i32> {
    let content = fs::read_to_string("/proc/net/wireless").ok()?;
    for line in content.lines().skip(2) {
        let mut parts = line.split_whitespace();
        let name = parts.next()?.trim_end_matches(':');
        if name != iface {
            continue;
        }
        // fields: status, link, level, noise
        let level = parts.nth(2)?;
        return level.trim_end_matches('.').parse::<f64>().ok().map(|v| v as i32);
    }
    None
}

/// SSID via `iw dev <iface> link`; None when `iw` missing or not associated.
fn wifi_ssid(iface: &str) -> Option<String> {
    let out = Command::new("iw").args(["dev", iface, "link"]).output().ok()?;
    if !out.status.success() {
        return None;
    }
    String::from_utf8_lossy(&out.stdout)
        .lines()
        .find_map(|l| l.trim_start().strip_prefix("SSID: ").and_then(decode_ssid))
}

// ---- wifi control via wpa_supplicant (wpa_cli) ----

#[derive(Debug, Clone, Serialize)]
pub struct WifiNetwork {
    pub ssid: String,
    pub bssid: String,
    pub signal_dbm: i32,
    /// True when the AP requires a passphrase (WPA/WEP flags present).
    pub secured: bool,
    /// This setup flow supports open and WPA/WPA2 personal (PSK) networks.
    pub supported: bool,
}

#[derive(Debug)]
pub enum WifiError {
    Command(String),
    Failed(String),
}

impl std::fmt::Display for WifiError {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        match self {
            WifiError::Command(e) => write!(f, "wpa_cli unavailable: {e}"),
            WifiError::Failed(e) => write!(f, "{e}"),
        }
    }
}

fn wpa_cli(iface: &str, args: &[&str]) -> Result<String, WifiError> {
    let out = Command::new("wpa_cli")
        .arg("-p")
        .arg("/run/wpa_supplicant/control")
        .arg("-i")
        .arg(iface)
        .args(args)
        .output()
        .map_err(|e| WifiError::Command(e.to_string()))?;
    let stdout = String::from_utf8_lossy(&out.stdout)
        .trim_end_matches(['\r', '\n']).to_string();
    if !out.status.success() || stdout.starts_with("FAIL") {
        return Err(WifiError::Failed(format!(
            "wpa_cli {} failed: {}",
            args.first().copied().unwrap_or("command"),
            if stdout.is_empty() {
                String::from_utf8_lossy(&out.stderr).trim().to_string()
            } else {
                stdout
            }
        )));
    }
    Ok(stdout)
}

/// Trigger a scan and return visible networks, strongest first,
/// deduplicated by SSID.
pub fn scan(iface: &str) -> Result<Vec<WifiNetwork>, WifiError> {
    // OK or FAIL-BUSY (scan already running) both mean results are coming.
    match wpa_cli(iface, &["scan"]) {
        Ok(_) => {}
        Err(WifiError::Failed(msg)) if msg.contains("FAIL-BUSY") => {}
        Err(e) => return Err(e),
    }
    // SCAN acknowledges the request before the driver has finished scanning.
    // Retry empty results for up to 15 seconds, including scans already in flight.
    poll_scan_results(|| {
        std::thread::sleep(std::time::Duration::from_secs(1));
        wpa_cli(iface, &["scan_results"])
    })
}

fn poll_scan_results(
    mut fetch: impl FnMut() -> Result<String, WifiError>,
) -> Result<Vec<WifiNetwork>, WifiError> {
    for _ in 0..15 {
        let nets = parse_scan_results(&fetch()?)?;
        if !nets.is_empty() {
            return Ok(nets);
        }
    }
    Ok(Vec::new())
}

fn parse_scan_results(raw: &str) -> Result<Vec<WifiNetwork>, WifiError> {
    let mut lines = raw.lines();
    let header = lines.next().unwrap_or_default();
    if !header.starts_with("bssid / frequency / signal level / flags / ssid") {
        return Err(WifiError::Failed(format!(
            "unexpected Wi-Fi scan response: {raw}"
        )));
    }
    let mut nets: Vec<WifiNetwork> = Vec::new();
    // Format: bssid \t frequency \t signal \t flags \t ssid
    for line in lines {
        let fields: Vec<&str> = line.split('\t').collect();
        if fields.len() < 5 {
            continue;
        }
        let Some(ssid) = decode_ssid(fields[4]) else { continue };
        if ssid.is_empty() {
            continue; // hidden network
        }
        let signal: i32 = fields[2].parse().unwrap_or(-100);
        let secured = fields[3].contains("WPA") || fields[3].contains("WEP")
            || fields[3].contains("SAE") || fields[3].contains("OWE");
        let supported = !secured || fields[3].contains("PSK");
        match nets.iter_mut().find(|n| n.ssid == ssid) {
            Some(existing) if existing.signal_dbm < signal => {
                existing.signal_dbm = signal;
                existing.bssid = fields[0].to_string();
                existing.secured = secured;
                existing.supported = supported;
            }
            Some(_) => {}
            None => nets.push(WifiNetwork {
                ssid,
                bssid: fields[0].to_string(),
                signal_dbm: signal,
                secured,
                supported,
            }),
        }
    }
    nets.sort_by_key(|n| -n.signal_dbm);
    Ok(nets)
}

// wpa_cli prints SSIDs using supplicant escapes (including UTF-8 bytes).
fn decode_ssid(raw: &str) -> Option<String> {
    let mut out = Vec::new();
    let mut bytes = raw.bytes();
    while let Some(byte) = bytes.next() {
        if byte != b'\\' {
            out.push(byte);
            continue;
        }
        out.push(match bytes.next()? {
            b'x' => {
                let high = (bytes.next()? as char).to_digit(16)?;
                let low = (bytes.next()? as char).to_digit(16)?;
                ((high << 4) | low) as u8
            }
            b'n' => b'\n',
            b'r' => b'\r',
            b't' => b'\t',
            b'e' => 27,
            other => other,
        });
    }
    String::from_utf8(out).ok()
}

/// Connect to an SSID without deleting a working saved network first.
/// Success means this network is associated and its config has been saved;
/// the caller still needs to wait for DHCP before offering to continue.
pub fn connect(iface: &str, ssid: &str, psk: Option<&str>) -> Result<(), WifiError> {
    connect_with(
        ssid,
        psk,
        |args| wpa_cli(iface, args),
        || std::thread::sleep(std::time::Duration::from_millis(500)),
    )
}

fn quoted_passphrase(value: &str) -> String {
    format!("\"{}\"", value.replace('\\', "\\\\").replace('"', "\\\""))
}

fn status_field<'a>(raw: &'a str, field: &str) -> Option<&'a str> {
    raw.lines().find_map(|line| {
        let (key, value) = line.split_once('=')?;
        (key == field).then_some(value)
    })
}

fn connect_with(
    ssid: &str,
    psk: Option<&str>,
    mut run: impl FnMut(&[&str]) -> Result<String, WifiError>,
    mut wait: impl FnMut(),
) -> Result<(), WifiError> {
    if ssid.is_empty() || ssid.len() > 32 {
        return Err(WifiError::Failed("Wi-Fi name must be 1–32 bytes".to_string()));
    }
    let encoded_psk = match psk {
        Some(p) if p.len() == 64 && p.bytes().all(|b| b.is_ascii_hexdigit()) => Some(p.to_string()),
        Some(p) if (8..=63).contains(&p.len()) && p.bytes().all(|b| (32..=126).contains(&b)) => {
            Some(quoted_passphrase(p))
        }
        Some(_) => return Err(WifiError::Failed(
            "Wi-Fi password must be 8–63 printable ASCII characters or a 64-digit hexadecimal key".to_string(),
        )),
        None => None,
    };
    let previous_status = run(&["status"])?;
    let previous_id = status_field(&previous_status, "id").map(str::to_owned);
    let id = run(&["add_network"])?;
    let id = id.trim();
    if id.is_empty() || !id.bytes().all(|b| b.is_ascii_digit()) {
        return Err(WifiError::Failed("Wi-Fi service returned an invalid network ID".to_string()));
    }
    // Hex SSIDs avoid supplicant quoting and preserve spaces and punctuation.
    let encoded_ssid: String = ssid.as_bytes().iter().map(|byte| format!("{byte:02x}")).collect();
    let result = (|| {
        run(&["set_network", id, "ssid", &encoded_ssid])?;
        match encoded_psk.as_deref() {
            Some(p) => { run(&["set_network", id, "psk", p])?; }
            None => { run(&["set_network", id, "key_mgmt", "NONE"])?; }
        }
        run(&["enable_network", id])?;
        run(&["select_network", id])?;
        for _ in 0..40 {
            wait();
            let status = run(&["status"])?;
            if status_field(&status, "wpa_state") == Some("COMPLETED")
                && status_field(&status, "id") == Some(id)
            {
                run(&["enable_network", "all"])?;
                run(&["save_config"])?;
                return Ok(());
            }
        }
        Err(WifiError::Failed(format!(
            "could not join '{ssid}' (wrong password or out of range)"
        )))
    })();
    if result.is_err() {
        // Leave existing saved credentials untouched when association or saving
        // fails, and restore the prior selection disabled by select_network.
        run(&["remove_network", id]).ok();
        if let Some(previous) = previous_id.as_deref() {
            run(&["select_network", previous]).ok();
        }
        run(&["enable_network", "all"]).ok();
    }
    result
}

/// Remove all saved entries matching the SSID.
pub fn forget(iface: &str, ssid: &str) -> Result<(), WifiError> {
    let raw = wpa_cli(iface, &["list_networks"])?;
    let mut removed = false;
    for line in raw.lines().skip(1) {
        let fields: Vec<&str> = line.split('\t').collect();
        if fields.len() >= 2 && fields[1] == ssid {
            wpa_cli(iface, &["remove_network", fields[0]])?;
            removed = true;
        }
    }
    if removed {
        wpa_cli(iface, &["save_config"]).ok();
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    const HEADER: &str = "bssid / frequency / signal level / flags / ssid\n";

    #[test]
    fn scan_preserves_spaces_and_decodes_ssid_bytes() {
        let raw = format!("{HEADER}aa:00:00:00:00:01\t2412\t-60\t[ESS]\t Home\\x20\\xc3\\xa9 ");
        assert_eq!(parse_scan_results(&raw).unwrap()[0].ssid, " Home é ");
    }

    #[test]
    fn scan_marks_enterprise_and_wep_as_unsupported() {
        let raw = format!(
            "{HEADER}aa:00:00:00:00:01\t2412\t-60\t[WPA2-EAP-CCMP][ESS]\tOffice\n\
             aa:00:00:00:00:02\t2412\t-70\t[WEP][ESS]\tLegacy\n"
        );
        let networks = parse_scan_results(&raw).unwrap();
        assert!(networks.iter().all(|network| network.secured && !network.supported));
    }

    #[test]
    fn failed_join_keeps_old_credentials_and_restores_selection() {
        let mut commands = Vec::new();
        let result = connect_with("Home", Some("password"), |args| {
            commands.push(args.iter().map(|arg| arg.to_string()).collect::<Vec<_>>());
            Ok(match args[0] {
                "status" => "id=7\nwpa_state=COMPLETED".to_string(),
                "add_network" => "8".to_string(),
                _ => "OK".to_string(),
            })
        }, || {});
        assert!(result.is_err()); // COMPLETED on the old network is not success.
        assert!(commands.iter().any(|c| c == &["remove_network", "8"]));
        assert!(commands.iter().any(|c| c == &["select_network", "7"]));
        assert!(!commands.iter().any(|c| c == &["remove_network", "7"]));
        assert!(!commands.iter().any(|c| c[0] == "save_config"));
    }

    #[test]
    fn save_failure_is_not_reported_as_a_successful_join() {
        let mut statuses = 0;
        let result = connect_with("Home", None, |args| {
            if args[0] == "save_config" {
                return Err(WifiError::Failed("save failed".to_string()));
            }
            Ok(match args[0] {
                "status" => {
                    statuses += 1;
                    if statuses == 1 { "wpa_state=DISCONNECTED".to_string() }
                    else { "id=8\nwpa_state=COMPLETED".to_string() }
                }
                "add_network" => "8".to_string(),
                _ => "OK".to_string(),
            })
        }, || {});
        assert!(result.is_err());
    }

    #[test]
    fn join_encodes_ssid_and_escapes_password_before_saving() {
        let mut commands = Vec::new();
        let mut statuses = 0;
        connect_with(" H\\\" ", Some("pass\\\"word"), |args| {
            commands.push(args.iter().map(|arg| arg.to_string()).collect::<Vec<_>>());
            Ok(match args[0] {
                "status" => {
                    statuses += 1;
                    if statuses == 1 { "wpa_state=DISCONNECTED".to_string() }
                    else { "id=8\nwpa_state=COMPLETED".to_string() }
                }
                "add_network" => "8".to_string(),
                _ => "OK".to_string(),
            })
        }, || {}).unwrap();
        assert!(commands.iter().any(|c| c == &["set_network", "8", "ssid", "20485c2220"]));
        let password = quoted_passphrase("pass\\\"word");
        assert!(commands.iter().any(|c| c == &["set_network", "8", "psk", &password]));
        assert_eq!(commands.last().unwrap(), &["save_config"]);
    }

    #[test]
    fn scan_distinguishes_empty_results_from_service_errors() {
        assert!(parse_scan_results(HEADER).unwrap().is_empty());
        assert!(parse_scan_results("Could not connect to wpa_supplicant").is_err());
        assert!(parse_scan_results("").is_err());
    }

    #[test]
    fn scan_waits_for_delayed_results() {
        let mut attempts = 0;
        let nets = poll_scan_results(|| {
            attempts += 1;
            if attempts < 5 {
                Ok(HEADER.to_string())
            } else {
                Ok(format!("{HEADER}aa:00:00:00:00:01\t2412\t-60\t[ESS]\tHome\n"))
            }
        })
        .unwrap();
        assert_eq!(attempts, 5);
        assert_eq!(nets[0].ssid, "Home");
    }

    #[test]
    fn scan_stops_retrying_empty_results() {
        let mut attempts = 0;
        let nets = poll_scan_results(|| {
            attempts += 1;
            Ok(HEADER.to_string())
        })
        .unwrap();
        assert_eq!(attempts, 15);
        assert!(nets.is_empty());
    }

    #[test]
    fn scan_keeps_strongest_ap_and_sorts_networks() {
        let raw = format!(
            "{HEADER}aa:00:00:00:00:01\t2412\t-80\t[WPA2-PSK-CCMP][ESS]\tHome\n\
             aa:00:00:00:00:02\t5180\t-40\t[WPA2-PSK-CCMP][ESS]\tHome\n\
             aa:00:00:00:00:03\t2412\t-60\t[ESS]\tGuest\n\
             aa:00:00:00:00:04\t2412\t-30\t[ESS]\t\n"
        );
        let nets = parse_scan_results(&raw).unwrap();
        assert_eq!(nets.len(), 2);
        assert_eq!(nets[0].ssid, "Home");
        assert_eq!(nets[0].bssid, "aa:00:00:00:00:02");
        assert_eq!(nets[0].signal_dbm, -40);
        assert!(nets[0].secured);
        assert_eq!(nets[1].ssid, "Guest");
        assert!(!nets[1].secured);
    }
}
