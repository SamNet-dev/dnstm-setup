# 🌐 dnstm-setup

> **Interactive DNS Tunnel Setup Wizard** — automated server deployment for unrestricted internet access.

Deploys [dnstm](https://github.com/net2share/dnstm) DNS tunnel servers with **Slipstream**, **DNSTT**, **NoizDNS**, and **VayDNS** protocols. Designed to help people in restricted regions stay connected to the free internet.

<p align="center">
  <a href="https://packetspan.com">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/SamNet-dev/SamNet-dev/main/assets/packetspan-dark.png">
      <img src="https://raw.githubusercontent.com/SamNet-dev/SamNet-dev/main/assets/packetspan-light.png" width="640" alt="PacketSpan: learn networking with free CCNA labs in your browser">
    </picture>
  </a>
  <br>
  <sub>From the maker of dnstm-setup: <a href="https://packetspan.com">packetspan.com</a> &nbsp;·&nbsp; <a href="https://packetspan.com/fa">نسخه فارسی</a></sub>
</p>

---

## 📑 Table of Contents

- [🆕 What's New in v1.5](#-whats-new-in-v15)
- [🔍 How DNS Tunneling Works](#-how-dns-tunneling-works)
- [🏗️ Architecture](#️-architecture)
- [📦 What Gets Installed](#-what-gets-installed)
- [✅ Prerequisites](#-prerequisites)
- [🚀 Quick Start](#-quick-start)
- [📋 Setup Steps Explained](#-setup-steps-explained)
- [🌍 DNS Records Guide](#-dns-records-guide)
- [⌨️ Usage](#️-usage)
- [❓ In-TUI Help System](#-in-tui-help-system)
- [📱 Client Apps](#-client-apps)
- [🛠️ Management Commands](#️-management-commands)
- [👤 SSH Tunnel User Management](#-ssh-tunnel-user-management)
- [🔐 SOCKS Proxy Authentication](#-socks-proxy-authentication)
- [🔌 Xray Backend Integration](#-xray-backend-integration)
- [🗑️ Uninstall](#️-uninstall)
- [📖 Manual Setup Guide](#-manual-setup-guide)
- [🔧 Troubleshooting](#-troubleshooting)
- [🙏 Acknowledgments](#-acknowledgments)
- [🔗 Related Projects](#-related-projects)
- [📖 Documentation & Guides](#-documentation--guides)
- [💖 Donate](#-donate)
- [📄 License](#-license)
- [👤 Author](#-author)
- [📖 راهنمای فارسی](#-راهنمای-فارسی)

---

## 🆕 What's New in v1.5

Version 1.5 is a rewrite that repairs the script and works with dnstm 0.8. **Already have a server? Run these two commands once:**

```bash
curl -fsSL -o dnstm-setup.sh https://raw.githubusercontent.com/SamNet-dev/dnstm-setup/master/dnstm-setup.sh
sudo bash dnstm-setup.sh --update
```

They update the script and dnstm, keep your tunnels, keys and logins, and repair old settings.

- **SOCKS tunnels work again** with dnstm 0.8 and later. Old hardening settings blocked its new SOCKS proxy.
- **NoizDNS tunnels really run NoizDNS.** With newer dnstm versions they silently ran plain DNSTT.
- **No more lockouts:** SSH accepts the usual number of keys again, and fail2ban never bans the address you set the server up from.
- **No more full disks:** tunnel messages are limited and stay out of `/var/log/syslog`. `--cleanup` frees the space they used.
- **`--harden` repairs** an existing setup: damaged programs, stopped services and outdated settings.
- **`--diag` tells you how to fix** what it finds, and checks your DNS records and whether the internet reaches your server.
- **`--uninstall` leaves nothing behind** and restores the DNS settings your server had before.
- **`--update`, `--cleanup` and `--version`** are new commands, and `dnstm-setup` is installed as a command: `sudo dnstm-setup --manage`.
- **Safer:** downloads are checked before they replace anything, passwords stay out of the process list, and a new 3x-ui panel can only be reached through SSH.
- **Tested** on Ubuntu 22.04 and 24.04 and on Debian 12 and 13, with real traffic through every tunnel type.

<details>
<summary><b>What came with v1.4</b></summary>

### ⚡ VayDNS Tunnels (Optimized)

Two new tunnel types — **VayDNS + SOCKS** (`v` subdomain) and **VayDNS + SSH** (`vz` subdomain). [VayDNS](https://github.com/net2share/vaydns) is an optimized fork of DNSTT by net2share with KCP/smux sessions, auto-recovery, and a leaner wire protocol. Runs in `-dnstt-compat` mode for backwards compatibility with existing SlipNet clients.

- **Up to 8 tunnels** (Slipstream + DNSTT + NoizDNS + VayDNS, each with SOCKS and SSH)
- **Zero extra configuration** — VayDNS binary is downloaded automatically during setup
- **Graceful degradation** — if the download fails, the script continues with other tunnel types
- **Transport option 4** in `--add-tunnel` TUI
- **`--monitor`** — new command for live tunnel stats (CPU, memory, uptime, connections)
- **`--diag`** — new command for comprehensive tunnel diagnostics

### 🔌 Xray Backend Integration (Optional)

New optional feature to connect an existing **3x-ui panel** (or raw Xray) to a DNS tunnel. Accessible via `--add-xray` or management menu option 8. This gives users modern proxy protocols tunneled through DNS:

- **Auto-detects** 3x-ui (native or Docker) — or **installs it for you** (full panel or headless mode)
- **4 protocols**: VLESS, Shadowsocks (chacha20-ietf-poly1305), VMess, Trojan
- **Internal-only inbound** on `127.0.0.1` — not exposed to the internet, only reachable through the DNSTT tunnel
- **Generates client configs** — SlipNet URL for the tunnel + client URI for Nekobox/v2rayNG
- **Compatible with common V2Ray clients** (Nekobox, v2rayNG and others)

### Other Improvements

- **9 DNS records** (was 5) — NS records for NoizDNS (`n`, `z`) and VayDNS (`v`, `vz`) subdomains
- **`--add-domain`** now creates NoizDNS and VayDNS tunnels for backup domains too
- **`--add-tunnel`** now offers 4 transport choices: Slipstream, DNSTT, NoizDNS, VayDNS
- **`--manage`** (TUI option 9) adds Change DNSTT MTU — update MTU on existing DNSTT tunnels without recreating them
- **`--status`** displays all tunnel info and SlipNet URLs including VayDNS
- **`--remove-tunnel`** properly cleans up Xray, NoizDNS, and VayDNS service overrides
- **Security hardening** — SQL injection prevention, cookie jar cleanup, restrictive file permissions, URL-safe base64 encoding
- **Portable code** — no `grep -P` (Perl regex), no `python3` dependency, pure bash URL encoding

</details>

---

## 🔍 How DNS Tunneling Works

DNS (Domain Name System) is the internet's phone book — every device on the planet needs it to work. DNS tunneling encodes your internet traffic inside DNS queries and responses.

> 💡 **Why DNS?** Censors can block VPNs, Tor, and direct connections, but they almost never block DNS because doing so would break the internet for everyone. Even during total internet shutdowns, DNS queries often still work through ISP resolvers.

**How it works:**

1. 📱 Your phone (running SlipNet) encodes internet traffic as DNS queries
2. 🔒 These queries look like normal DNS lookups (e.g., `abc123.t.yourdomain.com`)
3. 🌍 The queries travel through public DNS resolvers (Google `8.8.8.8`, Cloudflare `1.1.1.1`, etc.)
4. 🖥️ Your server receives the queries, decodes the hidden data, and forwards it to the real internet
5. ↩️ Responses travel back the same way, encoded inside DNS responses

Because the traffic looks like ordinary DNS resolution, it passes through filters undetected.

---

## 🏗️ Architecture

```
  📱 Phone (SlipNet App)
     |
     | DNS queries (encoded traffic)
     v
  🌍 Public DNS Resolver (8.8.8.8 / 1.1.1.1 / 9.9.9.9)
     |
     | DNS delegation (NS records point to your server)
     v
  🖥️ Your Server — Port 53
     |
     v
  🔀 DNS Router (multiplexes port 53)
     |
     +---> t.domain ---> Slipstream ---> SOCKS5 proxy ----------> 🌐 Internet
     |                    (QUIC + TLS)
     |
     +---> d.domain ---> DNSTT --------> SOCKS5 proxy ----------> 🌐 Internet
     |                    (Noise + Curve25519)
     |
     +---> s.domain ---> Slipstream ---> SSH Tunnel ------------> 🌐 Internet
     |                    (QUIC + TLS)   (port forwarding)
     |
     +---> ds.domain --> DNSTT --------> SSH Tunnel ------------> 🌐 Internet
     |                    (Noise + Curve25519) (port forwarding)
     |
     +---> n.domain ---> NoizDNS ------> SOCKS5 proxy ----------> 🌐 Internet
     |                    (DPI-resistant DNSTT fork)
     |
     +---> z.domain ---> NoizDNS ------> SSH Tunnel ------------> 🌐 Internet
     |                    (DPI-resistant)   (port forwarding)
     |
     +---> v.domain ---> VayDNS -------> SOCKS5 proxy ----------> 🌐 Internet
     |                    (optimized DNSTT, KCP/smux)
     |
     +---> vz.domain --> VayDNS -------> SSH Tunnel ------------> 🌐 Internet
     |                    (optimized)      (port forwarding)
     |
     +---> x.domain ---> DNSTT --------> Xray (VLESS/SS/VMess/Trojan) -> 🌐 Internet
                          (Noise + Curve25519) (optional, via --add-xray)
```

### 🔗 How DNS Delegation Works

When someone queries `t.yourdomain.com`, the global DNS system follows this chain:

1. Client asks its resolver: *"What is xyz.t.yourdomain.com?"*
2. Resolver asks Cloudflare (your domain's nameserver): *"What is t.yourdomain.com?"*
3. Cloudflare sees the NS record: *"For t.yourdomain.com, ask ns.yourdomain.com"*
4. Cloudflare sees the A record: *"ns.yourdomain.com is at `<your server IP>`"*
5. Resolver sends the query directly to your server on port 53
6. Your server's DNS Router receives it and routes to the correct tunnel

> This is why you need both an **A record** (telling the internet where your server is) and **NS records** (delegating subdomains to your server).

---

## 📦 What Gets Installed

| Component | Description | Details |
|---|---|---|
| 🎛️ **dnstm** | DNS Tunnel Manager | CLI tool that manages all tunnel binaries, services, and routing |
| 🔀 **DNS Router** | Port 53 multiplexer | Inspects incoming DNS queries and routes them to the correct tunnel by subdomain |
| ⚡ **Slipstream Server** | QUIC-based DNS tunnel | TLS encryption with self-signed certificates — Speed: **~63 KB/s** |
| 🔐 **DNSTT Server** | Classic DNS tunnel | Noise protocol with Curve25519 key pairs — Speed: **~42 KB/s** |
| 🛡️ **NoizDNS Server** | DPI-resistant DNS tunnel | Modified DNSTT fork with enhanced query encoding to evade Deep Packet Inspection — Speed: **~42 KB/s** |
| ⚡ **VayDNS Server** | Optimized DNS tunnel | DNSTT fork with KCP/smux sessions, auto-recovery, and leaner wire protocol — Speed: **~42 KB/s** |
| 🧦 **SOCKS5 proxy** | Built into dnstm | Shared by all SOCKS tunnels, only reachable on the server itself (port chosen by dnstm) |
| 👤 **sshtun-user** | SSH user manager | *(Optional)* Creates restricted users that can only do port forwarding |

### 🚇 Eight Tunnel Types

| Tunnel | Subdomain | Transport | Backend | Use Case |
|---|---|---|---|---|
| ⚡ **slip1** | `t.domain` | Slipstream (QUIC) | SOCKS | Fastest — recommended for most users |
| 🔐 **dnstt1** | `d.domain` | DNSTT (Noise) | SOCKS | Fallback if Slipstream is blocked |
| 🛡️ **noiz1** | `n.domain` | NoizDNS (DPI-resistant) | SOCKS | Best for heavy censorship / DPI environments |
| ⚡ **vay1** | `v.domain` | VayDNS (optimized) | SOCKS | Optimized DNSTT with auto-recovery |
| 🔑 **slip-ssh** | `s.domain` | Slipstream (QUIC) | SSH | When you need per-user authentication |
| 🔑 **dnstt-ssh** | `ds.domain` | DNSTT (Noise) | SSH | SSH fallback if Slipstream is blocked |
| 🛡️ **noiz-ssh** | `z.domain` | NoizDNS (DPI-resistant) | SSH | DPI-resistant SSH tunnel |
| ⚡ **vay-ssh** | `vz.domain` | VayDNS (optimized) | SSH | Optimized SSH tunnel with auto-recovery |

> 🧦 **SOCKS backend:** Optionally secured with SOCKS5 username/password authentication. Without auth, anyone who knows the domain can connect.
>
> 🔑 **SSH backend:** Requires username + password. Provides per-user access control. The SSH user is restricted — even if credentials leak, no one can access your server.
>
> 🛡️ **NoizDNS:** A DPI-resistant fork of DNSTT by [anonvector](https://github.com/anonvector) (same author as SlipNet). Uses alternative DNS query encoding designed to evade Deep Packet Inspection systems in heavily censored networks. In SlipNet, select **NoizDNS** as the tunnel type for `n` and `z` subdomains.
>
> ⚡ **VayDNS:** An optimized fork of DNSTT by [net2share](https://github.com/net2share/vaydns) with KCP/smux reliable sessions, auto-recovery on connection failure, and a leaner wire protocol. Runs in `-dnstt-compat` mode so existing SlipNet/DNSTT clients work. In SlipNet, select **DNSTT** as the tunnel type for `v` and `vz` subdomains.

---

## ✅ Prerequisites

Before running the script, you need:

### 1. 🖥️ A VPS (Virtual Private Server)
- Running **Ubuntu** or **Debian** (tested on Ubuntu 22.04 / 24.04 and Debian 12 / 13)
- Root access (SSH as root or sudo)
- Public IPv4 address
- Port 53 UDP open in any external firewall / hosting provider panel

### 2. 🌐 A Domain
- Any domain works (cheap TLDs like `.live`, `.xyz` are fine)
- [Cloudflare DNS](https://cloudflare.com) (free plan) is recommended: the script can create the records there for you. Any DNS provider that supports NS records for subdomains works
- You can buy domains from Namecheap, Cloudflare Registrar, or any registrar

### 3. 📥 curl
- Usually pre-installed on Ubuntu/Debian
- If missing, the script installs it for you

---

## 🚀 Quick Start

SSH into your server as root, then:

```bash
curl -fsSL -o dnstm-setup.sh https://raw.githubusercontent.com/SamNet-dev/dnstm-setup/master/dnstm-setup.sh
sudo bash dnstm-setup.sh
```

> 💡 **Tip:** Press **h** at any prompt for detailed help on that step.

### Add a Backup Domain

Already set up? Add another domain to the same server as a fallback:

```bash
sudo bash dnstm-setup.sh --add-domain
```

This creates a new set of tunnels on the same server with a different domain. If one domain gets blocked, the other still works.

### Update an Existing Server

```bash
sudo bash dnstm-setup.sh --update
```

Updates the script, then dnstm and its tunnel servers. Tunnels, keys and logins stay the same.

---

## 📋 Setup Steps Explained

The wizard has **12 steps**. Here's what each one does:

<details>
<summary><b>Step 1 — ✅ Pre-flight Checks</b></summary>

- Verifies you're running as root, on Ubuntu/Debian with systemd
- Installs missing tools (`curl`, `jq`, `dig`)
- Detects your server's public IPv4 address, and lets you correct it
</details>

<details>
<summary><b>Step 2 — 🌐 Domain Configuration</b></summary>

- Asks for your domain name (e.g. `example.com`)
- Removes spaces, `http://` and trailing slashes automatically
- Checks that it is a valid domain name
</details>

<details>
<summary><b>Step 3 — 📝 DNS Records</b></summary>

- **Automatic:** paste a Cloudflare API token and the script creates all 9 records (1 A + 8 NS). It asks before it changes a record that exists, and does not save the token
- **Manual:** shows exactly which records to create, and waits until you did
</details>

<details>
<summary><b>Step 4 — 🔓 Free Port 53</b></summary>

- Checks which program uses port 53
- If it is `systemd-resolved`, asks to turn off only its listener on port 53 (`DNSStubListener=no`). The server keeps the DNS servers it had
- Saves the original settings, so `--uninstall` can restore them
- If another program uses the port, tells you its name and stops
</details>

<details>
<summary><b>Step 5 — 📥 Install dnstm</b></summary>

- Downloads dnstm from its GitHub releases and checks its checksum
- Installs the tunnel servers, the DNS Router and the SOCKS proxy in multi-tunnel mode
- If an older dnstm is installed, offers to update it. Tunnels and keys stay
</details>

<details>
<summary><b>Step 6 — 🔥 Firewall</b></summary>

- Opens port 53 UDP in ufw, firewalld or iptables
- Warns if the server has its own nftables rules that block it
- Reminds you to check the firewall of your hosting provider
</details>

<details>
<summary><b>Step 7 — 🚇 Create Tunnels</b></summary>

- Creates 8 tunnels using `dnstm tunnel add`:
  - `slip1` — Slipstream + SOCKS on `t.yourdomain.com`
  - `dnstt1` — DNSTT + SOCKS on `d.yourdomain.com`
  - `slip-ssh` — Slipstream + SSH on `s.yourdomain.com`
  - `dnstt-ssh` — DNSTT + SSH on `ds.yourdomain.com`
  - `noiz1` — NoizDNS + SOCKS on `n.yourdomain.com`
  - `noiz-ssh` — NoizDNS + SSH on `z.yourdomain.com`
  - `vay1` — VayDNS + SOCKS on `v.yourdomain.com`
  - `vay-ssh` — VayDNS + SSH on `vz.yourdomain.com`
- Keeps tunnels that already exist, with their keys, when you run the setup again
- For networks with packet size limits, start the setup with `--mtu <512-1400>` (default 1232)
</details>

<details>
<summary><b>Step 8 — ▶️ Start Services</b></summary>

- Applies the service settings: limits, protection and less logging
- Runs the NoizDNS tunnels with the NoizDNS server
- Checks that the DNS Router and every tunnel really run
</details>

<details>
<summary><b>Step 9 — 🧦 SOCKS Proxy</b></summary>

- Asks if you want SOCKS5 authentication (recommended)
  - If yes: asks for a username (default: `proxy`) and a password, or generates one
  - If no: the proxy is open to anyone who knows a tunnel domain
- Keeps the login that is set when you run the setup again
</details>

<details>
<summary><b>Step 10 — 👤 SSH Tunnel User</b></summary>

- **Needed for the SSH tunnels** (`s`, `ds`, `z`, `vz`)
- Downloads `sshtun-user` and sets up the SSH server for restricted users
- Creates a user that can only forward ports: no shell, no commands
- Makes sure fail2ban does not ban the address you are connected from
</details>

<details>
<summary><b>Step 11 — 🧪 Verification Tests</b></summary>

Checks with real requests:
1. **SOCKS proxy** — reaches the internet, and refuses requests without the password
2. **Tunnels** — all of them run
3. **DNS Router** — answers on port 53
4. **SSH** — the server answers and the tunnel user exists
5. **DNS records** — every subdomain points to this server
6. **Internet** — public resolvers reach the server
</details>

<details>
<summary><b>Step 12 — 📊 Summary</b></summary>

Displays everything you need:
- Server IP and domain
- All tunnel endpoints
- DNSTT, NoizDNS, and VayDNS public keys
- `dnst://` share URLs for dnstc CLI client
- `slipnet://` deep-link URLs for SlipNet Android app (tap to import) — includes SOCKS credentials when auth is enabled
- SOCKS proxy credentials (if authentication was enabled) or warning if open
- SSH tunnel credentials (if configured) or warning if not set up
- List of DNS resolvers for SlipNet
- Client app download link
- Useful management commands
</details>

---

## 🌍 DNS Records Guide

The setup can create these records for you with a Cloudflare API token. To create them by hand, add them in your **Cloudflare** dashboard:

### Record 1 — A Record (Address)

| Field | Value |
|---|---|
| Type | `A` |
| Name | `ns` |
| IPv4 address | Your server's IP (e.g. `198.23.249.154`) |
| Proxy status | **DNS Only** (grey cloud — click to toggle OFF) |

> ☝️ This tells the internet: *"ns.yourdomain.com is at this IP address."*

### Records 2-9 — NS Records (Delegation)

| Type | Name | Target | Tunnel |
|---|---|---|---|
| `NS` | `t` | `ns.yourdomain.com` | Slipstream + SOCKS |
| `NS` | `d` | `ns.yourdomain.com` | DNSTT + SOCKS |
| `NS` | `n` | `ns.yourdomain.com` | NoizDNS + SOCKS (DPI-resistant) |
| `NS` | `v` | `ns.yourdomain.com` | VayDNS + SOCKS (optimized) |
| `NS` | `s` | `ns.yourdomain.com` | Slipstream + SSH |
| `NS` | `ds` | `ns.yourdomain.com` | DNSTT + SSH |
| `NS` | `z` | `ns.yourdomain.com` | NoizDNS + SSH (DPI-resistant) |
| `NS` | `vz` | `ns.yourdomain.com` | VayDNS + SSH (optimized) |

> ☝️ These tell the internet: *"For queries about t/d/n/v/s/ds/z/vz.yourdomain.com, ask ns.yourdomain.com (your server)."*

### ⚠️ Common Mistakes

| Mistake | Why it breaks |
|---|---|
| Using `tns` instead of `ns` | The A record name must be exactly `ns` |
| Leaving Cloudflare proxy ON 🟠 | Must be DNS Only (grey cloud ⚪) — orange cloud intercepts queries |
| Setting NS value to an IP | NS records must point to a hostname (`ns.yourdomain.com`), not an IP |
| Forgetting to save | Click Save after adding each record! |

---

## ⌨️ Usage

```bash
# 🚀 Run the interactive setup wizard (first time)
sudo bash dnstm-setup.sh

# 🎛️ Post-setup management menu (all actions in one place)
sudo bash dnstm-setup.sh --manage

# 🔧 Set custom DNSTT MTU (default: 1232, range: 512-1400)
sudo bash dnstm-setup.sh --mtu 1200

# 🌐 Add a backup domain with custom MTU
sudo bash dnstm-setup.sh --add-domain --mtu 1200

# 🚇 Add a single tunnel (interactive — Slipstream, DNSTT, NoizDNS, or VayDNS)
sudo bash dnstm-setup.sh --add-tunnel

# 🔌 Connect existing Xray panel (3x-ui) via DNS tunnel
sudo bash dnstm-setup.sh --add-xray

# 🔒 Repair an existing setup and harden all services
sudo bash dnstm-setup.sh --harden

# ❌ Remove a specific tunnel (interactive picker)
sudo bash dnstm-setup.sh --remove-tunnel
# Or specify the tag directly
sudo bash dnstm-setup.sh --remove-tunnel slip1

# 👤 Manage SSH tunnel users (add, list, update, delete)
sudo bash dnstm-setup.sh --users

# 📊 Show all tunnels, credentials, and share URLs
sudo bash dnstm-setup.sh --status

# 📈 Monitor tunnel usage (CPU, memory, connections, logs)
sudo bash dnstm-setup.sh --monitor

# 🔍 Find out what does not work, and how to fix it
sudo bash dnstm-setup.sh --diag

# ⬆️ Update this script, dnstm and the tunnel servers
sudo bash dnstm-setup.sh --update

# 🧹 Free disk space used by logs
sudo bash dnstm-setup.sh --cleanup

# 🗑️ Remove ALL installed components (nuclear option)
sudo bash dnstm-setup.sh --uninstall

# ❓ Show help (no root needed)
bash dnstm-setup.sh --help

# ℹ️ Show project information (no root needed)
bash dnstm-setup.sh --about

# 🏷️ Show the version (no root needed)
bash dnstm-setup.sh --version
```

> 💡 The setup also installs the script as a command. `sudo dnstm-setup --manage` then works from any folder.

---

## ❓ In-TUI Help System

Press **`h`** at any prompt during the interactive setup to open the help menu:

```
  ┌──────────────────────────────────────────────────────────┐
  │ Help — Pick a Topic                                      │
  └──────────────────────────────────────────────────────────┘

  1  Domains & DNS Basics
  2  DNS Records (Cloudflare Setup)
  3  Port 53 & systemd-resolved
  4  dnstm — DNS Tunnel Manager
  5  SSH Tunnel Users
  6  Architecture & How It Works

  ────────────────────────────────────────
  7  About

  Pick a topic (1-7) or Enter to go back:
```

Each topic gives deep explanations of how things work, why each step is needed, and what the terminology means. Browse multiple topics and return to the setup prompt when ready.

---

## 📱 Client Apps

### 🤖 Android — SlipNet

**SlipNet** supports all eight tunnel types.

📥 **Download:** https://github.com/anonvector/SlipNet/releases

| Setting | Value |
|---|---|
| 🌐 **Domain** | Your tunnel subdomain (e.g. `t.yourdomain.com`) |
| 🔍 **DNS Resolver** | Any public resolver (see below) |
| 🔄 **Transport** | Slipstream (for t/s), DNSTT (for d/ds/v/vz), or NoizDNS (for n/z) |
| 🔑 **Public Key** | The key shown by `--status` (all tunnels except t and s) |

### 🍎 iOS — HTTP Injector

**HTTP Injector** supports DNSTT tunnels (the `d` subdomain). Slipstream is not supported on iOS.

📥 **Download:** [App Store](https://apps.apple.com/us/app/http-injector/id1659992827)

| Setting | Value |
|---|---|
| 🔄 **Protocol** | DNS Tunnel (DNSTT) |
| 🌐 **Domain** | `d.yourdomain.com` |
| 🔍 **DNS Resolver** | Any public resolver (see below) |
| 🔑 **DNSTT Public Key** | The key of the `d` tunnel, shown by `--status` |

> ⚠️ iOS users can only use the **DNSTT tunnel** (`d` subdomain). Slipstream tunnels (`t`/`s`) are Android-only via SlipNet.

### 📊 Platform Support

| Platform | App | Slipstream (t/s) | DNSTT (d) |
|---|---|---|---|
| 🤖 Android | SlipNet | ✅ | ✅ |
| 🍎 iOS | HTTP Injector | ❌ | ✅ |

### 🔗 Share URLs

The setup generates two types of share URLs for easy client configuration:

| URL Scheme | App | How to Use |
|---|---|---|
| `dnst://` | **dnstc** (CLI client) | Import with `dnstc tunnel import dnst://...` |
| `slipnet://` | **SlipNet** (Android) | Tap the link on your phone — opens SlipNet and imports the profile automatically |

- **`dnst://`** URLs are generated by `dnstm tunnel share` and contain JSON-encoded tunnel config
- **`slipnet://`** URLs are generated by the setup script and contain all fields SlipNet needs (domain, resolver, public key, SSH credentials)
- HTTP Injector (iOS) does not support URL import — configure manually using the settings above

> 💡 The easiest way to set up a client is to copy a `slipnet://` link from the server summary and open it on your Android phone — SlipNet will import everything automatically.

### 🌍 Recommended DNS Resolvers

| Provider | IP | Note |
|---|---|---|
| 🔵 Google | `8.8.8.8:53` | Most widely available |
| 🟠 Cloudflare | `1.1.1.1:53` | Fast, privacy-focused |
| 🟣 Quad9 | `9.9.9.9:53` | Security-focused |
| 🔴 OpenDNS | `208.67.222.222:53` | Cisco-backed |
| 🟢 AdGuard | `94.140.14.14:53` | Ad-blocking DNS |
| 🔵 CleanBrowsing | `185.228.168.9:53` | Family-safe DNS |

> 💡 Try different resolvers if one doesn't work in your region. Some ISPs may block specific resolvers.

---

## 🛠️ Management Commands

After setup, manage your tunnels with these commands:

```bash
# 🎛️ Interactive management menu (all actions below in one menu)
sudo bash dnstm-setup.sh --manage

# 📊 Show everything: tunnels, credentials, share URLs (all in one)
sudo bash dnstm-setup.sh --status

# 🚇 Add a single tunnel (interactive — pick Slipstream/DNSTT/NoizDNS/VayDNS, backend, domain, tag)
sudo bash dnstm-setup.sh --add-tunnel

# 🔌 Add Xray backend (connect existing 3x-ui panel via DNS tunnel)
sudo bash dnstm-setup.sh --add-xray

# ❌ Remove a specific tunnel (interactive picker or pass tag directly)
sudo bash dnstm-setup.sh --remove-tunnel
sudo bash dnstm-setup.sh --remove-tunnel slip1

# 📋 View all tunnels and their status
dnstm tunnel list

# 🔗 Generate share URLs for a tunnel
# dnst:// URLs (for dnstc CLI client):
dnstm tunnel share -t slip1
dnstm tunnel share -t dnstt-ssh --user tunnel --password secret
# slipnet:// URLs (for SlipNet Android app) are generated automatically
# in the setup summary — tap the link on your phone to import the profile

# 📊 Check DNS Router status
dnstm router status

# 📜 View DNS Router logs
dnstm router logs

# 🔍 View logs for a specific tunnel
dnstm tunnel logs --tag slip1
dnstm tunnel logs --tag dnstt1
dnstm tunnel logs --tag slip-ssh

# ⏹️ Stop / ▶️ Start a specific tunnel
dnstm tunnel stop --tag slip1
dnstm tunnel start --tag slip1

# 🔀 Stop / Start the DNS Router
dnstm router stop
dnstm router start

# 🧪 Test the SOCKS proxy locally (its address and login: dnstm backend status -t socks)
# Without authentication:
curl --socks5 127.0.0.1:<PORT> https://api.ipify.org
# With SOCKS5 authentication:
curl --socks5-basic --proxy socks5://127.0.0.1:<PORT> --proxy-user user:pass https://api.ipify.org
```

---

## 👤 SSH Tunnel User Management

Manage SSH tunnel users after setup with the built-in user management TUI:

```bash
sudo bash dnstm-setup.sh --users
```

This opens an interactive menu:

| Option | Action |
|---|---|
| **1** | **List users** — show all SSH tunnel users |
| **2** | **Add user** — create a new tunnel user (with password or auto-generated) |
| **3** | **Change password** — update an existing user's password |
| **4** | **Delete user** — remove a user (with confirmation) |
| **5** | **Show share links** — links with the login of one user |
| **0** | **Back** |

> **What are SSH tunnel users?** These are restricted system users that can only create SSH tunnels (SOCKS proxy, port forwarding) — they have no shell access and cannot run commands on your server. They're required for the SSH-based tunnels (`s`, `ds`, `z` and `vz` subdomains).

If `sshtun-user` is not installed, the script will automatically download and configure it on first run.

---

## 🔐 SOCKS Proxy Authentication

During setup (Step 9), the wizard asks whether to enable SOCKS5 authentication on the SOCKS proxy. This controls access to the **SOCKS tunnels** (`t`, `d`, `n` and `v` subdomains).

### With Authentication (Recommended)

When enabled, the proxy requires a **username and password** for every SOCKS5 connection. This means:
- Only clients with the correct credentials can use the tunnel
- The `slipnet://` share URLs automatically include the credentials (clients auto-configure)

### Without Authentication

When disabled, the proxy is **open** — anyone who can resolve the DNS tunnel domain can connect. Security relies solely on the domain being secret.

### Changing Auth After Setup

```bash
sudo bash dnstm-setup.sh --manage
# Select option 6 → Configure SOCKS auth
```

Clients need a new share link afterwards. Show them with `--status`.

> **Note:** When adding a backup domain with `--add-domain`, the script keeps the SOCKS login and includes it in the new share URLs.

---

## 🔌 Xray Backend Integration

> **Optional feature** — connect an existing Xray panel (3x-ui) to a DNSTT tunnel for modern proxy protocol support.

If you already have a [3x-ui](https://github.com/mhsanaei/3x-ui) panel running on your server, this feature lets you route DNS tunnel traffic through Xray. Instead of the default SOCKS5 backend, users get access to **VLESS, Shadowsocks, VMess, or Trojan** protocols — all tunneled through DNS.

### How It Works

```
  📱 Phone
     |
     +-- SlipNet app -------> DNSTT tunnel (DNS queries on port 53)
     |   (transport layer)        |
     |                            v
     +-- Nekobox/v2rayNG --> 🖥️ Server: DNSTT decodes traffic
         (proxy protocol)        |
                                 v
                            Xray inbound (127.0.0.1 only)
                                 |
                                 v
                            🌐 Free Internet
```

**Key points:**
- **SlipNet** handles the DNSTT tunnel (transport — how traffic reaches the server through DNS)
- **Nekobox/v2rayNG** handles the proxy protocol (VLESS/SS/VMess/Trojan — what runs inside the tunnel)
- The Xray inbound listens on `127.0.0.1` only — it is **not exposed** to the internet, only reachable through the DNSTT tunnel
- Your existing 3x-ui panel manages the inbound — you can see it in the dashboard

### Supported Protocols

| Protocol | Description |
|---|---|
| **VLESS** | Lightweight, recommended — minimal overhead |
| **Shadowsocks** | Widely supported, uses chacha20-ietf-poly1305 |
| **VMess** | Original V2Ray protocol |
| **Trojan** | HTTPS-like traffic pattern |

### Usage

**Via CLI:**

```bash
# Add Xray backend (auto-detects 3x-ui, creates inbound + DNSTT tunnel)
sudo bash dnstm-setup.sh --add-xray

# Optionally set DNSTT MTU (works in any order)
sudo bash dnstm-setup.sh --add-xray --mtu 1100
sudo bash dnstm-setup.sh --mtu 1100 --add-xray
```

**Via Management Menu:**

```bash
sudo bash dnstm-setup.sh --manage
# Select option 8 → Xray backend
```

### What the Script Does

1. **Auto-detects** Xray installation (3x-ui panel or raw Xray binary)
2. **If not found, offers to install:**
   - **Full panel (3x-ui)** — web dashboard with user management, traffic stats, custom admin credentials and port
   - **Headless (Xray only)** — lightweight, no web panel, config.json managed directly
3. **Reads/sets credentials** for the panel (or generates them for headless mode)
4. **Creates a new inbound** on 127.0.0.1 (your chosen protocol: VLESS/SS/VMess/Trojan)
5. **Creates a DNSTT tunnel** with subdomain `x.yourdomain.com`
6. **Connects the tunnel** to the Xray inbound (instead of the SOCKS proxy)
7. **Generates** a SlipNet URL (for the tunnel) and a client URI (for the proxy protocol)

### Installation Modes

| Mode | What you get | Best for |
|---|---|---|
| **Full panel (3x-ui)** | Web dashboard, user management, traffic stats, data limits, expiry dates | Managing multiple users |
| **Headless (Xray only)** | Xray binary + config.json, no web UI, minimal resource usage | Single user, low-resource VPS |

When installing 3x-ui, you choose:
- **Admin username** (default: `admin`)
- **Admin password** (leave blank to generate one)
- **Panel web port** (default: `2053`)

The new panel only answers on the server itself. Open it through SSH from your computer:

```bash
ssh -L 2053:127.0.0.1:2053 root@<server IP>
```

Then open the address that the script shows, for example `http://127.0.0.1:2053/<path>`.

### Required DNS Record

After running `--add-xray`, add this record in Cloudflare:

| Type | Name | Value | Proxy |
|---|---|---|---|
| **NS** | `x` | `ns.yourdomain.com` | OFF (grey cloud) |

> This delegates `x.yourdomain.com` to your server, just like the other tunnel subdomains. More Xray tunnels use `x2`, `x3` and so on.

### Removing an Xray Tunnel

```bash
sudo bash dnstm-setup.sh --remove-tunnel xray1
```

This removes the DNSTT tunnel and its settings. The Xray inbound itself is **not** removed automatically:
- **Panel mode (3x-ui):** Delete the inbound from the 3x-ui web dashboard
- **Headless mode:** Edit `/usr/local/etc/xray/config.json` and remove the inbound entry manually

### Prerequisites

- **dnstm-setup** must be already configured (run the full setup first)
- `curl` and `jq` are required (`jq` is auto-installed if missing)
- **3x-ui is optional** — if not installed, the script offers to install it for you (full panel or headless)

<details>
<summary><b>📱 Client Setup Guide (SlipNet + Nekobox)</b></summary>

### Step-by-Step Client Configuration

After running `--add-xray`, the script outputs two URLs:

1. **SlipNet URL** (`slipnet://...`) — configures the DNSTT tunnel
2. **Client URI** (`vless://...` / `ss://...` / etc.) — configures the proxy protocol

#### Step 1: Import the DNSTT tunnel into SlipNet

1. Open **SlipNet** on your Android phone
2. Copy the `slipnet://` URL from the setup output
3. Tap **Import from clipboard** in SlipNet (or open the URL directly — it auto-imports)
4. The tunnel profile is created automatically

#### Step 2: Enable Proxy Only Mode in SlipNet

1. In SlipNet's settings, enable **"Proxy Only Mode"** and connect
2. SlipNet now opens a local port that leads through the tunnel straight to the Xray inbound. It does NOT proxy your phone's traffic itself
3. This port is **the proxy port of the SlipNet profile + 1**, so `127.0.0.1:1081` with the default profile port 1080

#### Step 3: Add the Xray link in Nekobox (or v2rayNG)

1. Open **Nekobox** (or any V2Ray-compatible app)
2. Tap **Add proxy** → **Import from clipboard**
3. Paste the client URI (`vless://...`, `ss://...`, `vmess://...`, or `trojan://...`)
4. The link already points to `127.0.0.1:1081`. No proxy chain is needed. If you changed the proxy port in SlipNet, change the port here to match

#### Step 4: Exclude SlipNet from Nekobox

1. In Nekobox, open the per-app proxy settings
2. Exclude **SlipNet** from the VPN
3. This prevents a routing loop (Nekobox trying to send SlipNet's own traffic through SlipNet)

Then connect SlipNet first and Nekobox second.

> **Note:** The address in the link is `127.0.0.1` because the client connects through the DNSTT tunnel, not directly to the server.

</details>

---

## 🗑️ Uninstall

To remove everything installed by this script:

```bash
sudo bash dnstm-setup.sh --uninstall
```

**Removes:**
- ✅ All tunnels with their keys, the DNS Router and the SOCKS proxy
- ✅ dnstm, the tunnel servers and `/etc/dnstm`
- ✅ SSH tunnel users and their SSH server settings
- ✅ All service, log and firewall-ban settings of this script

**Restores** the DNS settings your server had before the setup (`systemd-resolved`, `/etc/resolv.conf`).

**Not removed:**
- ⚠️ Xray/3x-ui and the inbounds created via `--add-xray` — delete them in the 3x-ui dashboard
- ⚠️ DNS records — delete them at your DNS provider
- ⚠️ Packages that were installed (`jq`, `fail2ban`)

---

## 📖 Manual Setup Guide

If you prefer to set things up manually step by step (without this script), follow the complete manual guide:

📝 **[Complete Guide to Setting Up a DNS Tunnel](https://telegra.ph/Complete-Guide-to-Setting-Up-a-DNS-Tunnel-03-04)** *(Farsi)*

---

## 🔧 Troubleshooting

**Start with these two commands.** The first finds the problem and says how to fix it, the second repairs the setup:

```bash
sudo bash dnstm-setup.sh --diag
sudo bash dnstm-setup.sh --harden
```

<details>
<summary><b>🔴 Tunnels stopped working after an update of dnstm</b></summary>

Versions of this script before 1.5 wrote settings that do not fit dnstm 0.8. Update the script; it repairs them:

```bash
sudo bash dnstm-setup.sh --update
sudo bash dnstm-setup.sh --harden
```
</details>

<details>
<summary><b>🔴 Port 53 is used by another program</b></summary>

```bash
# See which program it is
ss -ulnp | grep -E ':53\b'
```

The setup handles `systemd-resolved` itself. Stop any other DNS server (for example `dnsmasq` or `bind9`) with `systemctl disable --now <name>`, then run the setup again.
</details>

<details>
<summary><b>🔴 A tunnel is not running</b></summary>

```bash
dnstm tunnel list
dnstm tunnel logs --tag slip1
dnstm router logs
```
</details>

<details>
<summary><b>🔴 DNS records not working</b></summary>

- Make sure the A record name is exactly `ns` (not `tns`, not `ns1`)
- Make sure the A record proxy is **OFF** (grey cloud ⚪, not orange 🟠)
- NS record values must be `ns.yourdomain.com` (not an IP address)
- Wait 5–10 minutes after creating records
- `--diag` asks the name servers of your domain directly. A plain `dig NS t.yourdomain.com` often shows nothing even if all is right, because the tunnel server does not answer such questions
</details>

<details>
<summary><b>🔴 SlipNet can't connect</b></summary>

- Try different DNS resolvers (`8.8.8.8`, `1.1.1.1`, `9.9.9.9`)
- Import the share link from `--status` again; it has the right type and key
- If it connects but no data arrives, try a lower MTU: `--manage`, option 9
- Check that port 53 UDP is open in your hosting provider's firewall panel
</details>

<details>
<summary><b>🔴 The disk is full</b></summary>

```bash
sudo bash dnstm-setup.sh --cleanup
```
</details>

---

## 🙏 Acknowledgments

This project builds on the incredible work of these open-source projects:

| Protocol | Author | Repository | Description |
|---|---|---|---|
| 🔐 **DNSTT** | David Fifield | [bamsoftware.com/software/dnstt](https://www.bamsoftware.com/software/dnstt/) | DNS tunnel using Noise protocol with Curve25519 encryption. Supports UDP DNS, DoH, and DoT. |
| ⚡ **Slipstream** | EndPositive | [EndPositive/slipstream](https://github.com/EndPositive/slipstream) | High-performance covert channel over DNS, powered by QUIC multipath with adaptive congestion control. |

Thank you to **David Fifield** and **EndPositive** for making internet freedom possible through their research and open-source contributions. 🫡

---

## 🔗 Related Projects

| Project | Description |
|---|---|
| 🎛️ [dnstm](https://github.com/net2share/dnstm) | DNS Tunnel Manager CLI |
| ⚡ [VayDNS](https://github.com/net2share/vaydns) | Optimized DNSTT fork with KCP/smux sessions |
| 👤 [sshtun-user](https://github.com/net2share/sshtun-user) | Restricted SSH tunnel user manager |
| 📱 [SlipNet](https://github.com/anonvector/SlipNet) | Android VPN client for DNS tunnels |

---

## 📖 Documentation & Guides

For detailed tutorials and related tools, visit SamNet:

- **[Complete DNS Tunneling Guide](https://www.samnet.dev/learn/guides/dns-tunneling-guide/)** — Full walkthrough: how DNS tunneling works, all 8 tunnel types, setup, client configuration, Xray integration, and troubleshooting
- **[Every Way to Bypass Internet Censorship](https://www.samnet.dev/learn/guides/bypass-internet-censorship/)** — DNS tunneling compared to VPN, Tor, VLESS+Reality, and other methods
- **[Complete DNS Guide](https://www.samnet.dev/learn/guides/complete-dns-guide/)** — How DNS works, record types, caching, security, and DNS tunneling explained
- **[Fortify — Server Security Hardener](https://www.samnet.dev/learn/guides/fortify-server-hardening/)** — Harden your DNS tunnel server after setup
- **[3X-UI Panel Setup](https://www.samnet.dev/learn/networking/xui-setup/)** — Set up the Xray backend for DNS tunnel integration
- **[Cloudflare Setup Guide](https://www.samnet.dev/learn/networking/cloudflare-setup/)** — DNS record management for your tunnel domain
- **[Server Hardening Guide](https://www.samnet.dev/learn/security/server-hardening/)** — Secure your VPS
- **[VPN Leak Test](https://www.samnet.dev/tools/vpn-leak-test/)** — Verify your tunnel is hiding your IP
- **[DNS Toolbox](https://www.samnet.dev/tools/dns-toolbox/)** — Check your NS records are set correctly
- **[Port Scanner](https://www.samnet.dev/tools/port-scanner/)** — Verify port 53 is open

---

## 💖 Donate

If this project helps you or someone you know access the free internet, consider supporting continued development:

### 👉 **[samnet.dev/donate](https://www.samnet.dev/donate/)**

---

## 📄 License

MIT

---

## 👤 Author

Made By **SamNet Technologies** — Saman

🔗 https://github.com/SamNet-dev

---

<div dir="rtl">

# 📖 راهنمای فارسی

## dnstm-setup — ابزار نصب خودکار تانل DNS

ابزار نصب تعاملی (Interactive) برای راه‌اندازی سرور تانل DNS جهت دسترسی به اینترنت آزاد. این اسکریپت تمام مراحل نصب و پیکربندی را به صورت خودکار انجام می‌دهد.

> 🆕 **نسخه ۱.۵ منتشر شد.** اگر قبلاً سرور راه انداخته‌اید، یک بار دو دستور زیر را اجرا کنید. تانل‌ها، کلیدها و رمزها حفظ می‌شوند و مشکلات نسخه‌های قبلی (مثل کار نکردن تانل‌های SOCKS با dnstm جدید) برطرف می‌شود.

</div>

```bash
curl -fsSL -o dnstm-setup.sh https://raw.githubusercontent.com/SamNet-dev/dnstm-setup/master/dnstm-setup.sh
sudo bash dnstm-setup.sh --update
```

<div dir="rtl">

---

## 🔍 تانل DNS چیست؟

تانل DNS روشی برای عبور ترافیک اینترنت از طریق درخواست‌های DNS است. از آنجا که DNS تقریباً هرگز مسدود نمی‌شود (حتی در زمان قطعی اینترنت)، این تکنولوژی یک کانال قابل اعتماد برای دسترسی به اینترنت فراهم می‌کند.

> 💡 **چرا DNS؟** سانسورکنندگان می‌توانند VPN، Tor و اتصالات مستقیم را مسدود کنند، اما تقریباً هرگز DNS را مسدود نمی‌کنند زیرا این کار اینترنت را برای همه خراب می‌کند.

**نحوه عملکرد:**

1. 📱 گوشی شما (با اپلیکیشن SlipNet) ترافیک اینترنت را به صورت درخواست‌های DNS رمزگذاری می‌کند
2. 🔒 این درخواست‌ها مانند جستجوی DNS معمولی به نظر می‌رسند
3. 🌍 درخواست‌ها از طریق DNS resolverهای عمومی (مانند 8.8.8.8) عبور می‌کنند
4. 🖥️ سرور شما درخواست‌ها را دریافت، رمزگشایی و به اینترنت واقعی ارسال می‌کند
5. ↩️ پاسخ‌ها به همین روش برمی‌گردند

---

## 🏗️ معماری سیستم

</div>

```
  📱 گوشی (اپلیکیشن SlipNet)
     |
     | درخواست‌های DNS (ترافیک رمزگذاری شده)
     v
  🌍 DNS Resolver عمومی (8.8.8.8 / 1.1.1.1)
     |
     v
  🖥️ سرور شما — پورت 53
     |
     v
  🔀 DNS Router (مالتی‌پلکسر)
     |
     +---> t.domain  ---> Slipstream ---> SOCKS5 proxy ----------> 🌐 اینترنت
     +---> d.domain  ---> DNSTT --------> SOCKS5 proxy ----------> 🌐 اینترنت
     +---> n.domain  ---> NoizDNS ------> SOCKS5 proxy ----------> 🌐 اینترنت (مقاوم DPI)
     +---> v.domain  ---> VayDNS -------> SOCKS5 proxy ----------> 🌐 اینترنت (بهینه)
     +---> s.domain  ---> Slip+SSH -----> تانل SSH --------------> 🌐 اینترنت
     +---> ds.domain --> DNSTT+SSH ----> تانل SSH --------------> 🌐 اینترنت
     +---> z.domain  ---> NoizDNS+SSH --> تانل SSH --------------> 🌐 اینترنت (مقاوم DPI)
     +---> vz.domain ---> VayDNS+SSH ---> تانل SSH --------------> 🌐 اینترنت (بهینه)
     +---> x.domain  ---> DNSTT --------> Xray (VLESS/SS/VMess/Trojan) -> 🌐 اینترنت
                          (اختیاری، با --add-xray)
```

<div dir="rtl">

---

## ✅ پیش‌نیازها

### 1. 🖥️ سرور (VPS)
- سیستم‌عامل **Ubuntu** یا **Debian** (تست شده روی Ubuntu 22.04 / 24.04 و Debian 12 / 13)
- دسترسی root (SSH به عنوان root)
- آدرس IP عمومی (IPv4)
- پورت 53 (UDP) در فایروال باز باشد

### 2. 🌐 دامنه
- هر دامنه‌ای قابل استفاده است (دامنه‌های ارزان مثل `.live`، `.xyz` کافی هستند)
- استفاده از [Cloudflare DNS](https://cloudflare.com) (پلن رایگان) پیشنهاد می‌شود، چون اسکریپت می‌تواند رکوردها را خودش آنجا بسازد. هر سرویس DNS که رکورد NS برای ساب‌دامین داشته باشد هم کار می‌کند
- می‌توانید دامنه را از Namecheap یا هر ثبت‌کننده‌ای بخرید

### 3. 📥 curl
- معمولاً روی Ubuntu/Debian نصب است
- اگر نصب نباشد، اسکریپت خودش آن را نصب می‌کند

---

## 🚀 نصب سریع

وارد سرور خود شوید (SSH) و دستورات زیر را اجرا کنید:

</div>

```bash
curl -fsSL -o dnstm-setup.sh https://raw.githubusercontent.com/SamNet-dev/dnstm-setup/master/dnstm-setup.sh
sudo bash dnstm-setup.sh
```

<div dir="rtl">

> 💡 در هر مرحله کلید **h** را بزنید تا راهنمای کامل آن بخش نمایش داده شود.

### افزودن دامنه پشتیبان

اگر قبلاً نصب انجام شده، می‌توانید دامنه دیگری به همان سرور اضافه کنید:

</div>

```bash
sudo bash dnstm-setup.sh --add-domain
```

<div dir="rtl">

اگر یک دامنه مسدود شود، دامنه دیگر همچنان کار می‌کند.

### مدیریت کاربران SSH

بعد از نصب، می‌توانید کاربران تانل SSH رو مدیریت کنید:

</div>

```bash
sudo bash dnstm-setup.sh --users
```

<div dir="rtl">

---

## 🌍 تنظیمات DNS در Cloudflare

اسکریپت می‌تواند این رکوردها را با API Token کلادفلر خودکار بسازد. اگر می‌خواهید دستی بسازید، این‌ها را در داشبورد Cloudflare ایجاد کنید:

### رکورد 1 — A Record

| فیلد | مقدار |
|---|---|
| Type | `A` |
| Name | `ns` |
| IPv4 | آدرس IP سرور شما |
| Proxy | **DNS Only** (ابر خاکستری ⚪ — نه نارنجی 🟠!) |

### رکوردهای 2 تا 9 — NS Record

| Type | Name | Target | تانل |
|---|---|---|---|
| `NS` | `t` | `ns.yourdomain.com` | Slipstream + SOCKS |
| `NS` | `d` | `ns.yourdomain.com` | DNSTT + SOCKS |
| `NS` | `n` | `ns.yourdomain.com` | NoizDNS + SOCKS (مقاوم DPI) |
| `NS` | `v` | `ns.yourdomain.com` | VayDNS + SOCKS (بهینه) |
| `NS` | `s` | `ns.yourdomain.com` | Slipstream + SSH |
| `NS` | `ds` | `ns.yourdomain.com` | DNSTT + SSH |
| `NS` | `z` | `ns.yourdomain.com` | NoizDNS + SSH (مقاوم DPI) |
| `NS` | `vz` | `ns.yourdomain.com` | VayDNS + SSH (بهینه) |

### ⚠️ اشتباهات رایج

| اشتباه | چرا خراب می‌کند |
|---|---|
| استفاده از `tns` به جای `ns` | نام رکورد A باید دقیقاً `ns` باشد |
| روشن بودن پروکسی Cloudflare 🟠 | باید خاموش باشد (ابر خاکستری ⚪) |
| قرار دادن IP به جای دامنه | مقدار NS باید `ns.yourdomain.com` باشد نه آدرس IP |
| فراموش کردن ذخیره | بعد از هر رکورد حتماً Save بزنید! |

---

## 📋 مراحل نصب

اسکریپت شامل **۱۲ مرحله** است:

1. ✅ **بررسی‌های اولیه** — root بودن، سیستم‌عامل، نصب ابزارهای لازم، شناسایی IP سرور
2. 🌐 **پیکربندی دامنه** — وارد کردن نام دامنه
3. 📝 **رکوردهای DNS** — ساخت خودکار با API Token کلادفلر، یا نمایش رکوردها برای ساخت دستی
4. 🔓 **آزادسازی پورت 53** — فقط بخش پورت 53 سرویس systemd-resolved خاموش می‌شود و تنظیمات DNS سرور حفظ می‌شود
5. 📥 **نصب dnstm** — دانلود و نصب مدیر تانل DNS، یا به‌روزرسانی نسخه قدیمی
6. 🔥 **فایروال** — باز کردن پورت 53 (UDP)
7. 🚇 **ایجاد تانل‌ها** — ساخت ۸ تانل؛ تانل‌های موجود با کلیدهایشان حفظ می‌شوند
8. ▶️ **شروع سرویس‌ها** — راه‌اندازی روتر و تمام تانل‌ها
9. 🧦 **پروکسی SOCKS** — انتخاب نام کاربری و رمز عبور (پیشنهادی)
10. 👤 **کاربر SSH** — ایجاد کاربر محدود برای تانل SSH (بدون آن تانل‌های SSH کار نمی‌کنند)
11. 🧪 **تست‌های نهایی** — پروکسی، تانل‌ها، روتر، SSH، رکوردهای DNS و دسترسی از اینترنت
12. 📊 **خلاصه** — نمایش تمام اطلاعات اتصال و لینک‌های dnst:// (برای dnstc) و slipnet:// (برای اپ SlipNet)

---

## 🚇 هشت نوع تانل

| تانل | ساب‌دامین | پروتکل | سرعت | توضیح |
|---|---|---|---|---|
| ⚡ **Slipstream + SOCKS** | `t` | QUIC + TLS | ~63 KB/s | سریع‌ترین — پیشنهادی برای اکثر کاربران |
| 🔐 **DNSTT + SOCKS** | `d` | Noise + Curve25519 | ~42 KB/s | جایگزین اگر Slipstream مسدود شود |
| 🛡️ **NoizDNS + SOCKS** | `n` | NoizDNS (مقاوم DPI) | ~42 KB/s | بهترین برای محیط‌های سانسور شدید |
| ⚡ **VayDNS + SOCKS** | `v` | VayDNS (بهینه) | ~42 KB/s | نسخه بهینه DNSTT با بازیابی خودکار |
| 🔑 **Slipstream + SSH** | `s` | QUIC + TLS + SSH | ~60 KB/s | نیاز به نام کاربری و رمز عبور |
| 🔑 **DNSTT + SSH** | `ds` | Noise + Curve25519 + SSH | ~40 KB/s | جایگزین SSH اگر Slipstream مسدود شود |
| 🛡️ **NoizDNS + SSH** | `z` | NoizDNS + SSH (مقاوم DPI) | ~40 KB/s | تانل SSH مقاوم در برابر DPI |
| ⚡ **VayDNS + SSH** | `vz` | VayDNS + SSH (بهینه) | ~40 KB/s | تانل SSH بهینه با بازیابی خودکار |

> 🧦 **بک‌اند SOCKS:** امکان فعال‌سازی احراز هویت SOCKS5 با نام کاربری و رمز عبور. بدون احراز هویت، هر کسی که دامنه را بداند می‌تواند وصل شود.
>
> 🔑 **بک‌اند SSH:** نیاز به نام کاربری و رمز عبور. حتی اگر رمز لو برود، کاربر فقط می‌تواند تانل بزند و دسترسی shell ندارد.

---

## 📱 اپلیکیشن‌های کلاینت

### 🤖 اندروید — SlipNet

**SlipNet** از هر هشت نوع تانل پشتیبانی می‌کند.

📥 **دانلود:** https://github.com/anonvector/SlipNet/releases

| تنظیم | مقدار |
|---|---|
| 🌐 **Domain** | ساب‌دامین تانل (مثلاً `t.yourdomain.com`) |
| 🔍 **DNS Resolver** | یکی از resolverهای عمومی (جدول زیر) |
| 🔄 **Transport** | Slipstream (برای t/s)، DNSTT (برای d/ds/v/vz) یا NoizDNS (برای n/z) |
| 🔑 **Public Key** | کلیدی که `--status` نشان می‌دهد (برای همه تانل‌ها به جز t و s) |

### 🍎 iOS — HTTP Injector

**HTTP Injector** فقط از تانل DNSTT (ساب‌دامین `d`) پشتیبانی می‌کند. Slipstream روی iOS پشتیبانی نمی‌شود.

📥 **دانلود:** [App Store](https://apps.apple.com/us/app/http-injector/id1659992827)

| تنظیم | مقدار |
|---|---|
| 🔄 **Protocol** | DNS Tunnel (DNSTT) |
| 🌐 **Domain** | `d.yourdomain.com` |
| 🔍 **DNS Resolver** | یکی از resolverهای عمومی (جدول زیر) |
| 🔑 **DNSTT Public Key** | کلید تانل `d` که `--status` نشان می‌دهد |

> ⚠️ کاربران iOS فقط می‌توانند از **تانل DNSTT** (ساب‌دامین `d`) استفاده کنند. تانل‌های Slipstream (`t`/`s`) فقط روی اندروید با SlipNet کار می‌کنند.

### 📊 پشتیبانی پلتفرم‌ها

| پلتفرم | اپلیکیشن | Slipstream (t/s) | DNSTT (d) |
|---|---|---|---|
| 🤖 اندروید | SlipNet | ✅ | ✅ |
| 🍎 iOS | HTTP Injector | ❌ | ✅ |

### 🔗 لینک‌های اشتراک‌گذاری

اسکریپت دو نوع لینک اشتراک‌گذاری تولید می‌کند:

| نوع لینک | اپلیکیشن | نحوه استفاده |
|---|---|---|
| `dnst://` | **dnstc** (کلاینت خط فرمان) | وارد کردن با `dnstc tunnel import dnst://...` |
| `slipnet://` | **SlipNet** (اندروید) | روی لینک بزنید — اپ باز میشه و پروفایل خودکار اضافه میشه |

- لینک‌های `dnst://` توسط دستور `dnstm tunnel share` تولید می‌شوند و شامل اطلاعات JSON تانل هستند
- لینک‌های `slipnet://` توسط اسکریپت تولید می‌شوند و شامل تمام اطلاعات مورد نیاز SlipNet هستند (دامنه، resolver، کلید عمومی، اطلاعات SSH)
- HTTP Injector (iOS) از لینک پشتیبانی نمی‌کند — تنظیمات را دستی وارد کنید

> 💡 ساده‌ترین راه: لینک `slipnet://` را از خلاصه سرور کپی کنید و روی گوشی اندرویدتان باز کنید — SlipNet همه چیز را خودکار وارد می‌کند.

### 🌍 DNS Resolverهای پیشنهادی

| ارائه‌دهنده | آدرس | توضیح |
|---|---|---|
| 🔵 Google | `8.8.8.8:53` | پراستفاده‌ترین |
| 🟠 Cloudflare | `1.1.1.1:53` | سریع و خصوصی |
| 🟣 Quad9 | `9.9.9.9:53` | امنیت‌محور |
| 🔴 OpenDNS | `208.67.222.222:53` | پشتیبانی Cisco |
| 🟢 AdGuard | `94.140.14.14:53` | مسدودکننده تبلیغات |
| 🔵 CleanBrowsing | `185.228.168.9:53` | مناسب خانواده |

> 💡 اگر یک resolver کار نکرد، resolverهای دیگر را امتحان کنید. بعضی ISPها ممکن است برخی resolverها را مسدود کنند.

---

## 🛠️ دستورات مدیریتی

بعد از نصب، از این دستورات برای مدیریت تانل‌ها استفاده کنید:

</div>

```bash
# 🎛️ منوی مدیریت تعاملی (تمام عملیات در یک منو)
sudo bash dnstm-setup.sh --manage

# 📊 نمایش همه چیز: تانل‌ها، اطلاعات احراز هویت، لینک‌های اشتراک‌گذاری
sudo bash dnstm-setup.sh --status

# 🚇 افزودن یک تانل (تعاملی — انتخاب پروتکل، بک‌اند، دامنه)
sudo bash dnstm-setup.sh --add-tunnel

# 🔌 اتصال پنل Xray (3x-ui) به تانل DNS (اختیاری)
sudo bash dnstm-setup.sh --add-xray

# ❌ حذف یک تانل خاص (تعاملی یا مستقیم)
sudo bash dnstm-setup.sh --remove-tunnel
sudo bash dnstm-setup.sh --remove-tunnel slip1

# 🔍 پیدا کردن مشکل و راه حل آن
sudo bash dnstm-setup.sh --diag

# 🔒 تعمیر و ایمن‌سازی سرویس‌ها
sudo bash dnstm-setup.sh --harden

# ⬆️ به‌روزرسانی اسکریپت و dnstm
sudo bash dnstm-setup.sh --update

# 🧹 آزاد کردن فضای دیسک که لاگ‌ها گرفته‌اند
sudo bash dnstm-setup.sh --cleanup

# 📋 نمایش تمام تانل‌ها و وضعیت آنها
dnstm tunnel list

# 🔗 ایجاد لینک اشتراک‌گذاری (dnst:// برای dnstc)
dnstm tunnel share -t slip1
dnstm tunnel share -t dnstt-ssh --user tunnel --password secret
# لینک‌های slipnet:// برای اپ SlipNet خودکار در خلاصه نصب نمایش داده می‌شوند
# — لینک رو تو گوشی اندروید باز کنید تا پروفایل وارد SlipNet بشه

# 📊 بررسی وضعیت روتر
dnstm router status

# 📜 مشاهده لاگ‌های روتر
dnstm router logs

# 🔍 مشاهده لاگ تانل خاص
dnstm tunnel logs --tag slip1
dnstm tunnel logs --tag dnstt1
dnstm tunnel logs --tag slip-ssh

# ⏹️ توقف / ▶️ شروع یک تانل
dnstm tunnel stop --tag slip1
dnstm tunnel start --tag slip1

# 🔀 توقف / شروع روتر DNS
dnstm router stop
dnstm router start

# 🧪 تست پروکسی SOCKS (آدرس و رمز: dnstm backend status -t socks)
# بدون احراز هویت:
curl --socks5 127.0.0.1:<PORT> https://api.ipify.org
# با احراز هویت SOCKS5:
curl --socks5-basic --proxy socks5://127.0.0.1:<PORT> --proxy-user user:pass https://api.ipify.org
```

<div dir="rtl">

---

## 👤 مدیریت کاربران SSH

بعد از نصب، کاربران تانل SSH رو با منوی مدیریتی مدیریت کنید:

</div>

```bash
sudo bash dnstm-setup.sh --users
```

<div dir="rtl">

این دستور یک منوی تعاملی باز می‌کند:

| گزینه | عملکرد |
|---|---|
| **1** | **لیست کاربران** — نمایش تمام کاربران تانل SSH |
| **2** | **افزودن کاربر** — ساخت کاربر جدید (با رمز دستی یا خودکار) |
| **3** | **تغییر رمز** — بروزرسانی رمز عبور یک کاربر |
| **4** | **حذف کاربر** — حذف کاربر (با تأیید) |
| **5** | **لینک‌های اشتراک‌گذاری** — لینک‌ها با رمز یک کاربر |
| **0** | **بازگشت** |

> **کاربران تانل SSH چی هستن؟** کاربران محدود سیستمی هستن که فقط می‌تونن تانل SSH بزنن (پروکسی SOCKS، فوروارد پورت) — دسترسی shell ندارن و نمی‌تونن روی سرور شما دستوری اجرا کنن. برای تانل‌های SSH (ساب‌دامین‌های `s`، `ds`، `z` و `vz`) لازمن.

اگر `sshtun-user` نصب نباشد، اسکریپت خودکار آن را دانلود و تنظیم می‌کند.

---

## 🔧 عیب‌یابی

**اول این دو دستور را اجرا کنید.** اولی مشکل را پیدا می‌کند و راه حل را می‌گوید، دومی تنظیمات را تعمیر می‌کند:

</div>

```bash
sudo bash dnstm-setup.sh --diag
sudo bash dnstm-setup.sh --harden
```

<div dir="rtl">

### 🔴 برنامه دیگری از پورت 53 استفاده می‌کند

اسکریپت خودش `systemd-resolved` را مدیریت می‌کند. اگر برنامه دیگری (مثل `dnsmasq` یا `bind9`) پورت را گرفته، آن را متوقف کنید و نصب را دوباره اجرا کنید:

</div>

```bash
ss -ulnp | grep -E ':53\b'
systemctl disable --now dnsmasq
```

<div dir="rtl">

### 🔴 تانل‌ها شروع نمی‌شوند

</div>

```bash
dnstm tunnel list
dnstm tunnel logs --tag slip1
dnstm router logs
```

<div dir="rtl">

### 🔴 SlipNet وصل نمی‌شود
- DNS resolverهای مختلف را امتحان کنید
- لینک اشتراک‌گذاری را از `--status` دوباره وارد کنید؛ نوع تانل و کلید درست در آن هست
- اگر وصل می‌شود ولی دیتا رد نمی‌شود، MTU کمتر را امتحان کنید: `--manage` و بعد گزینه ۹
- پورت 53 (UDP) باید در فایروال هاستینگ باز باشد

---

## 🗑️ حذف کامل (Uninstall)

</div>

```bash
sudo bash dnstm-setup.sh --uninstall
```

<div dir="rtl">

این دستور تمام اجزا (تانل‌ها و کلیدها، روتر، dnstm، پروکسی SOCKS، کاربران تانل SSH و تنظیمات اسکریپت) را حذف می‌کند و تنظیمات DNS قبلی سرور را برمی‌گرداند.

**حذف نمی‌شود:**
- ⚠️ پنل Xray/3x-ui و اینباندهای ساخته شده با `--add-xray` — از داشبورد 3x-ui حذف کنید
- ⚠️ رکوردهای DNS — از سرویس DNS خود حذف کنید
- ⚠️ بسته‌های نصب شده (`jq` و `fail2ban`)

---

## 📖 راهنمای نصب دستی

اگر ترجیح می‌دهید مراحل را به صورت دستی (بدون این اسکریپت) انجام دهید:

📝 **[راهنمای کامل راه‌اندازی تانل DNS](https://telegra.ph/Complete-Guide-to-Setting-Up-a-DNS-Tunnel-03-04)**

---

## 📖 مستندات و راهنماها

برای آموزش‌های مرحله به مرحله و ابزارهای مرتبط:

- **[راهنمای کامل تانل DNS](https://www.samnet.dev/learn/guides/dns-tunneling-guide/)** — آموزش کامل: نحوه کار تانل DNS، همه ۸ نوع تانل، نصب و عیب‌یابی
- **[همه روش‌های دور زدن سانسور](https://www.samnet.dev/learn/guides/bypass-internet-censorship/)** — مقایسه تانل DNS با VPN، Tor، VLESS+Reality و روش‌های دیگر
- **[آموزش پنل 3X-UI](https://www.samnet.dev/learn/networking/xui-setup/?lang=fa)** — تنظیم بک‌اند Xray برای یکپارچگی با تانل DNS
- **[تست نشتی VPN](https://www.samnet.dev/tools/vpn-leak-test/)** — بررسی مخفی بودن آی‌پی واقعی
- **[DNS Toolbox](https://www.samnet.dev/tools/dns-toolbox/)** — بررسی صحت رکوردهای NS

---

## 💖 حمایت مالی

اگر این پروژه به شما یا کسی که می‌شناسید کمک کرده تا به اینترنت آزاد دسترسی داشته باشد، می‌توانید از ادامه توسعه حمایت کنید:

### 👉 **[samnet.dev/donate](https://www.samnet.dev/donate/)**

---

## 👤 سازنده

ساخته شده توسط **SamNet Technologies** — سامان

🔗 https://github.com/SamNet-dev

</div>
