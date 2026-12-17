# Config Generator — OpenWrt LuCI × OpenClash

> **Disclaimer — For educational purposes only.** This project is provided for education and personal configuration management only. Use it only with accounts, servers, and networks that you own or are authorized to manage. You are solely responsible for how you use it and for complying with all applicable laws and the terms of service of any provider. The author is not responsible for any misuse, damage, or loss.

A LuCI web page for OpenWrt that turns a list of **bugs** (card/domain entries) and **accounts** into a Clash/Mihomo config YAML for OpenClash — with presets, multi-account overlays, groups, rules, and DNS editing. No terminal editing, no copying 90+ proxy blocks by hand.

![Generate tab](screenshots/generate.png)

## Features

- **Multi account** — server, WS TLS name, wildcard suffix, credential, port, notes, expiry.
- **Bug / card manager** — name, address, methods (`WS`, `SNI`, `Wildcard`), protocols (`Trojan`, `VLESS`, `VMess`), per-bug overrides (server, SNI, Host, path, port, cipher, alterId, UDP, TLS, skip-cert-verify), per-bug account binding.
- **Presets** — `STANDAR (SEKARANG)`, `POLOSAN`, `FALLBACK 2 AKUN`, `LOAD-BALANCE 2 AKUN`, `AUTO-TEST`, `FALLBACK BUG`, `GAME DIRECT`, `MULTI-METODE`.
- **Default output is plain** — only `proxies:` — every extra feature is an explicit checkbox.
- **Groups** — per-bug (`BUG - name`), per-method (`MODE - WS/SNI/Wildcard`), auto fastest (`AUTO - Tercepat`), fallback (`AUTO - Cadangan`), load-balance (`AUTO - Bagi Rata`), manual (`SEMUA - Pilih Manual`), and a top selector `PILIH DI SINI` used as the `MATCH` target.
- **Rules & DNS editor** — separate toggles for DNS enable, fake-IP, adblock, ad domain, LAN direct, game direct (GEOSITE or DOMAIN-KEYWORD list), plus editable rule table and DNS lists.
- **Defaults tab** — proxy defaults (name format, port, paths per protocol, cipher, alterId, toggles) and general options (profile, tcp-concurrent, unified-delay, ip-version, sniffer).
- **Generate** — pick accounts, bugs, methods, protocols, output filename, preview the YAML, download, **set active + restart OpenClash**, and rollback to the previous config.
- **Account overlay hook** — generated proxies store `x-akun` / `x-mode` markers; a custom OpenClash overwrite hook re-applies account values on every start, so changing an account updates all proxies without regenerating.
- **Tabbed UI** — native LuCI tab menu, six tabs, compact layout inside the OpenWrt theme.
- **Watermark** — generated configs start with a YAML comment linking back to this repo.

## Screenshots

| | |
|---|---|
| **GENERATE** | **ACCOUNT** |
| ![Generate](screenshots/generate.png) | ![Account](screenshots/account.png) |
| **BUG** | **GROUP** |
| ![Bug](screenshots/bug.png) | ![Group](screenshots/group.png) |
| **RULES & DNS** | **DEFAULTS** |
| ![Rules & DNS](screenshots/rules-dns.png) | ![Defaults](screenshots/defaults.png) |

*(Screenshots use demo data — no real accounts or credentials.)*

## Requirements

- OpenWrt 21.02+ / 23.05+ with LuCI (tested on 23.05.4, `luci-compat` installed).
- [OpenClash](https://github.com/vernesong/OpenClash) with the Meta/Mihomo core (provides `ruby` + YAML library used by the overlay hook).
- The `files/` and hook are installed by `install.sh`; no packages are needed beyond what OpenClash already installs.

## Quick Setup

Open a terminal on the OpenWrt router (SSH `ssh root@192.168.1.1` or **Services → Terminal** in LuCI) and paste:

```sh
wget -qO- https://raw.githubusercontent.com/imcholis/config-generator-openwrt/main/install.sh | sh
```

If `raw.githubusercontent.com` is blocked, use the jsDelivr mirror:

```sh
wget -qO- https://cdn.jsdelivr.net/gh/imcholis/config-generator-openwrt@main/install.sh | sh
```

The script is non-interactive and idempotent. It:

1. downloads the four LuCI files into `/usr/lib/lua/luci/...`;
2. merges the account overlay block into `/etc/openclash/custom/openclash_custom_overwrite.sh` (or creates the file if missing, backup kept as `.bak`);
3. clears the LuCI cache.

Then refresh LuCI — the menu **Services → Config Generator** appears. Open `http://192.168.1.1/cgi-bin/luci/admin/services/generator`.

> The installer and `uninstall.sh` also work offline: copy the repo to the router and run `sh install.sh`.

## Usage

### Tabs

| Tab | What it does |
|---|---|
| **GENERATE** | Preset buttons, account/bug selection, method & protocol filters, output filename, `Set aktif + restart OpenClash`, **Preview**, **Generate**, download last file, **Rollback**. |
| **ACCOUNT** | Manage accounts. Saving changes to server / TLS / suffix / credential / port restarts OpenClash automatically. |
| **BUG** | Manage cards; paginated 10 per page; add, edit, delete, and `Seed 31 Kartu Audit`. |
| **GROUP** | Feature checkboxes + optional group editor table (token members `@BUG`, `@BUG:WS`, `@AKUN:slug`, `@PROXIES`). |
| **RULES & DNS** | DNS fields, rule toggles, editable rule table, game-direct mode. |
| **DEFAULTS** | Proxy defaults and general options. |

### Picking a group in the Clash dashboard

The generated config uses descriptive group names:

| Group | Purpose |
|---|---|
| `PILIH DI SINI` | Top selector used by `MATCH` — pick the strategy here |
| `AUTO - Tercepat` | URL-test over the bug groups, picks the fastest alive |
| `AUTO - Cadangan` | Fallback over the bug groups |
| `AUTO - Bagi Rata` | Load-balance over the bug groups |
| `SEMUA - Pilih Manual` | Manual select over all bug groups |
| `MODE - WS` / `MODE - SNI` / `MODE - Wildcard` | Select over all bugs of that method |
| `BUG - <name>` | Select a specific bug |

Example: open `PILIH DI SINI` → choose `AUTO - Tercepat`, or `BUG - Zoom` for a single card.

### Plain output example

With all feature checkboxes off (preset `POLOSAN`), the output contains only `proxies:`:

```yaml
# Config Generator (for educational purposes only) - https://github.com/imcholis/config-generator-openwrt
proxies:
- name: WS - Cloudfront - Trojan
  type: trojan
  server: 13.249.231.84
  port: 443
  password: <credential>
  sni: <ws_tls_name>
  ...
  x-akun: utama
  x-mode: WS
```

## How it works

- State lives in `/etc/openclash/generator/data.json`; accounts are mirrored to `/etc/openclash/generator/accounts.conf` for the hook.
- Generated configs are written to `/etc/openclash/config/<name>.yaml`.
- Each proxy carries `x-akun` and `x-mode` markers (ignored by Mihomo). The hook block (between `# >>> config-generator` and `# <<< config-generator` in `openclash_custom_overwrite.sh`) reads `accounts.conf` and rewrites server/TLS/Host/credential on every OpenClash start. Proxies without markers fall back to name-prefix parsing for backwards compatibility.
- Every generated YAML starts with a comment watermark: `# Config Generator (for educational purposes only) - https://github.com/imcholis/config-generator-openwrt`. YAML comments do not affect parsing.
- Activating a config runs `uci set openclash.config.config_path=...`, commits, touches the file (to bypass OpenClash quick-start) and restarts OpenClash. The previous active path is stored for **Rollback**.

## Uninstall

```sh
wget -qO- https://raw.githubusercontent.com/imcholis/config-generator-openwrt/main/uninstall.sh | sh
```

This removes the four LuCI files and the hook block; `/etc/openclash/generator/` data is kept. Add `--purge` to also delete the data:

```sh
wget -qO- https://raw.githubusercontent.com/imcholis/config-generator-openwrt/main/uninstall.sh | sh -s -- --purge
```

## Troubleshooting

- **Menu not visible** — refresh LuCI (hard refresh) or clear cache: `rm -rf /tmp/luci-indexcache* /tmp/luci-modulecache` then reload.
- **Hook overlay not applied** — OpenClash quick-start skips the hook when nothing changed; saving an account in the UI touches the active config. Check `/tmp/openclash.log` for `overwrite applied (accounts.conf)`.
- **`AUTO - Tercepat` shows a dead group right after restart** — health checks take a few seconds after OpenClash starts; the url-test then moves to an alive group.
- **Config test** — check a generated file before activating: `/etc/openclash/clash -t -d /etc/openclash -f /etc/openclash/config/<name>.yaml`.
- **Missing `luci-compat`** — this page uses Lua controllers; install `luci-compat` (OpenClash depends on it).

## Repository layout

```
install.sh              one-line installer (downloads files/ from this repo)
uninstall.sh            removes installed files + hook block
files/
  usr/lib/lua/luci/model/generator_core.lua        data, presets, YAML builder
  usr/lib/lua/luci/controller/generator.lua        menu, actions, tabbed UI
  usr/lib/lua/luci/view/generator/index.htm        header/footer + scoped CSS
  etc/openclash/custom/akun_overlay_block.sh       hook block (markers included)
screenshots/            UI screenshots (demo data)
```

## Credits

- [Loyalsoldier/clash-rules](https://github.com/Loyalsoldier/clash-rules) — adblock rule provider (`reject.txt`).
- [OpenClash](https://github.com/vernesong/OpenClash) — custom overwrite hook and runtime.
- The 31 bug cards in `SEED_CARDS` are example data from the original author's provider audit.
