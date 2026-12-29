#!/usr/bin/env bash
#
# dnstm-setup v1.5.0
# Interactive DNS Tunnel Setup
# Sets up Slipstream + DNSTT + NoizDNS + VayDNS tunnels for censorship-resistant internet access
#
# Made By SamNet Technologies - Saman
# GitHub: github.com/SamNet-dev/dnstm-setup
# License: MIT

# No "set -e": every command that can fail is checked where it runs.
set -uo pipefail

# "su" without a dash keeps the PATH of the user, which has no sbin folders
export PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin:${PATH:-}"

VERSION="1.5.0"
TOTAL_STEPS=12

REPO_RAW_URL="${DNSTM_SETUP_URL:-https://raw.githubusercontent.com/SamNet-dev/dnstm-setup/master/dnstm-setup.sh}"
DNSTM_RELEASE_URL="https://github.com/net2share/dnstm/releases/latest/download"
NOIZDNS_RELEASE_URL="https://github.com/SamNet-dev/dnstm-setup/releases/download/noizdns-v1.0"
NOIZDNS_RAW_URL="https://raw.githubusercontent.com/anonvector/noizdns-deploy/main/bin"
XUI_INSTALL_URL="https://raw.githubusercontent.com/MHSanaei/3x-ui/master/install.sh"
XRAY_INSTALL_URL="https://github.com/XTLS/Xray-install/raw/main/install-release.sh"
CF_API="${DNSTM_CF_API:-https://api.cloudflare.com/client/v4}"

# Oldest dnstm this script is written for. Older servers still work, but some
# actions (MTU change, SOCKS login with special characters) need an update.
DNSTM_MIN="0.8.0"

BIN_DIR="/usr/local/bin"
INSTALL_PATH="${BIN_DIR}/dnstm-setup"
NOIZDNS_BIN="${BIN_DIR}/noizdns-server"
UNIT_DIR="/etc/systemd/system"
DNSTM_DIR="/etc/dnstm"
SSH_CRED_FILE="${DNSTM_DIR}/ssh-credentials"
XRAY_CONF_DIR="${DNSTM_DIR}/xray"
STATE_DIR="/var/lib/dnstm-setup"
RESOLVED_DROPIN="/etc/systemd/resolved.conf.d/10-dnstm-no-stub.conf"
JOURNALD_DROPIN="/etc/systemd/journald.conf.d/10-dnstm-limit.conf"
RSYSLOG_FILTER="/etc/rsyslog.d/10-dnstm-suppress.conf"
SSHD_COMPAT="/etc/ssh/sshd_config.d/50-dnstm-compat.conf"
FAIL2BAN_LOCAL="/etc/fail2ban/jail.d/zz-dnstm-admin.local"
XRAY_HEADLESS_CONFIG="/usr/local/etc/xray/config.json"
XUI_BIN="/usr/local/x-ui/x-ui"

DOMAIN=""
SERVER_IP=""
SSH_USER=""
SSH_PASS=""
DNSTT_MTU=1232
DNS_TOUCHED=false
EXIT_REEXEC=86

# ─── Colors & Formatting ───────────────────────────────────────────────────────

if [[ -t 1 && -z "${NO_COLOR:-}" ]]; then
    RED=$'\033[0;31m' GREEN=$'\033[0;32m' YELLOW=$'\033[1;33m' CYAN=$'\033[0;36m'
    BOLD=$'\033[1m' DIM=$'\033[2m' NC=$'\033[0m'
else
    RED="" GREEN="" YELLOW="" CYAN="" BOLD="" DIM="" NC=""
fi

CHECK="${GREEN}[✓]${NC}"
CROSS="${RED}[✗]${NC}"
WARN="${YELLOW}[!]${NC}"
INFO="${CYAN}[i]${NC}"

# ─── Output Helpers ────────────────────────────────────────────────────────────

print_ok()   { printf '  %s %s\n' "$CHECK" "$1"; }
print_fail() { printf '  %s %s\n' "$CROSS" "$1"; }
print_warn() { printf '  %s %s\n' "$WARN" "$1"; }
print_info() { printf '  %s %s\n' "$INFO" "$1"; }
print_dim()  { printf '  %s%s%s\n' "$DIM" "$1" "$NC"; }

die() {
    print_fail "$1"
    exit 1
}

# repeat_char <char> <count>
repeat_char() {
    local i out=""
    for ((i = 0; i < $2; i++)); do out+="$1"; done
    printf '%s' "$out"
}

# pad <text> <width> - text followed by spaces up to width. printf counts bytes
# and not characters, so it cannot pad text such as "—".
pad() {
    local n=$(($2 - ${#1}))
    ((n < 0)) && n=0
    printf '%s%*s' "$1" "$n" ""
}

print_header() {
    local line
    line=$(repeat_char '─' 60)
    printf '\n%s┌%s┐%s\n' "${BOLD}${CYAN}" "$line" "$NC"
    printf '%s│%s %s%s│%s\n' "${BOLD}${CYAN}" "$NC" "$(pad "$1" 59)" "${BOLD}${CYAN}" "$NC"
    printf '%s└%s┘%s\n\n' "${BOLD}${CYAN}" "$line" "$NC"
}

print_step() {
    local line
    line=$(repeat_char '━' 60)
    printf '\n%s%s%s\n' "${BOLD}${CYAN}" "$line" "$NC"
    printf '  %s[%s/%s]%s  %s%s%s\n' "$BOLD" "$1" "$TOTAL_STEPS" "$NC" "$BOLD" "$2" "$NC"
    printf '%s%s%s\n\n' "${BOLD}${CYAN}" "$line" "$NC"
}

print_section() {
    printf '  %s%s%s\n' "$BOLD" "$1" "$NC"
    printf '  %s%s%s\n' "$DIM" "$(repeat_char '─' 40)" "$NC"
}

print_box() {
    local width=58 l line
    for l in "$@"; do
        ((${#l} + 2 > width)) && width=$((${#l} + 2))
    done
    line=$(repeat_char '─' "$width")
    printf '  %s┌%s┐%s\n' "$DIM" "$line" "$NC"
    for l in "$@"; do
        printf '  %s│%s %s%s│%s\n' "$DIM" "$NC" "$(pad "$l" $((width - 1)))" "$DIM" "$NC"
    done
    printf '  %s└%s┘%s\n' "$DIM" "$line" "$NC"
}

# print_double_box <color> <text>...
print_double_box() {
    local color="$1" w=54 border l left
    shift
    border=$(repeat_char '═' "$w")
    printf '\n%s  ╔%s╗\n  ║%*s║\n' "$color" "$border" "$w" ""
    for l in "$@"; do
        left=$(((w - ${#l}) / 2))
        printf '  ║%*s%s%*s║\n' "$left" "" "$l" $((w - ${#l} - left)) ""
    done
    printf '  ║%*s║\n  ╚%s╝%s\n\n' "$w" "" "$border" "$NC"
}

banner() {
    print_double_box "${BOLD}${CYAN}" "dnstm-setup v${VERSION}" "Interactive DNS Tunnel Setup"
}

# show_tail <text> [lines] - last lines of a command's output, indented
show_tail() {
    local line
    while IFS= read -r line; do
        [[ -n "${line//[[:space:]]/}" ]] && printf '      %s%s%s\n' "$DIM" "$line" "$NC"
    done < <(tail -n "${2:-6}" <<<"$1")
    return 0
}

# ─── Prompts ───────────────────────────────────────────────────────────────────
#
# Answers come from the terminal, also when the script itself is piped into bash.
# Without a terminal they come from standard input.

INPUT_FD=0
if { exec {INPUT_FD}</dev/tty; } 2>/dev/null; then :; else INPUT_FD=0; fi

# read_answer <variable> [read options] - stops the script when the input ends,
# so that no prompt can loop forever or take a default nobody chose.
read_answer() {
    local __var="$1" __line=""
    shift
    if ! IFS= read -r "$@" __line <&"$INPUT_FD" && [[ -z "$__line" ]]; then
        printf '\n'
        print_fail "Input ended before this question was answered. Stopping."
        exit 1
    fi
    __line="${__line%$'\r'}"
    printf -v "$__var" '%s' "$__line"
}

trim() {
    local s="$1"
    s="${s#"${s%%[![:space:]]*}"}"
    printf '%s' "${s%"${s##*[![:space:]]}"}"
}

# ask <variable> <question> [default]
ask() {
    local __name="$1" __question="$2" __default="${3:-}" __reply __hint=""
    [[ -n "$__default" ]] && __hint=" [${__default}]"
    while true; do
        printf '  %s%s%s%s %s(h=help)%s: ' "$BOLD" "$__question" "$NC" "$__hint" "$DIM" "$NC"
        read_answer __reply
        __reply=$(trim "$__reply")
        if [[ "$__reply" == [Hh] ]]; then
            show_help_menu
            continue
        fi
        printf -v "$__name" '%s' "${__reply:-$__default}"
        return 0
    done
}

# ask_hidden <variable> <question> - for keys and passwords that already exist
ask_hidden() {
    local __name="$1" __reply
    printf '  %s%s%s %s(not shown while you type)%s: ' "$BOLD" "$2" "$NC" "$DIM" "$NC"
    read_answer __reply -s
    printf '\n'
    printf -v "$__name" '%s' "$(trim "$__reply")"
}

# confirm <question> [y|n]
confirm() {
    local hint="[y/N]" reply
    [[ "${2:-n}" == "y" ]] && hint="[Y/n]"
    while true; do
        printf '\n  %s%s%s %s %s[h=help]%s ' "$BOLD" "$1" "$NC" "$hint" "$DIM" "$NC"
        read_answer reply
        reply=$(trim "$reply")
        case "${reply:-${2:-n}}" in
            [Yy] | [Yy][Ee][Ss]) return 0 ;;
            [Nn] | [Nn][Oo]) return 1 ;;
            [Hh]) show_help_menu ;;
            *) print_warn "Please answer y or n." ;;
        esac
    done
}

press_enter() {
    local _reply
    printf '\n  %s%s%s' "$DIM" "${1:-Press Enter to go back...}" "$NC"
    read_answer _reply
}

# ─── Help System ──────────────────────────────────────────────────────────────

# help_page <title> - prints a help page from standard input. Lines that start
# with "# " are headings.
help_page() {
    local line border
    border=$(repeat_char '─' 58)
    printf '\n  %s┌%s┐%s\n' "${BOLD}${CYAN}" "$border" "$NC"
    printf '  %s│%s %s%s%s%s│%s\n' "${BOLD}${CYAN}" "$NC" "$BOLD" "$(pad "$1" 57)" "$NC" "${BOLD}${CYAN}" "$NC"
    printf '  %s└%s┘%s\n\n' "${BOLD}${CYAN}" "$border" "$NC"
    while IFS= read -r line; do
        if [[ "$line" == "# "* ]]; then
            printf '  %s%s%s\n' "$BOLD" "${line#\# }" "$NC"
        else
            printf '  %s\n' "$line"
        fi
    done
}

help_topic_domain() {
    help_page "1. Domains & DNS Basics" <<'EOF'
# What is a domain?
A domain (e.g. example.com) is a human-readable address
on the internet. DNS tunneling uses domains to encode
data inside DNS queries, making your traffic look like
normal DNS resolution.

# Why do you need one?
DNS tunnels work by making DNS queries for subdomains
of YOUR domain. The DNS system routes these queries to
your server, which decodes the hidden data. Without a
domain you own, you can't receive these queries.

# How DNS delegation works
When you create NS records pointing t.example.com to
ns.example.com (your server), you tell the global DNS
system: 'For any query about t.example.com, ask my
server directly.' This is how tunnel traffic finds you.

# Where to buy a domain
- Namecheap (namecheap.com) — cheap, privacy included
- Cloudflare Registrar — at-cost pricing
- Any registrar works. Cloudflare DNS (free plan) is
  recommended: this script can create the records there.

# Subdomains used by this script
If your domain is example.com:
  t.example.com   ->  Slipstream + SOCKS tunnel
  d.example.com   ->  DNSTT + SOCKS tunnel
  n.example.com   ->  NoizDNS + SOCKS tunnel
  v.example.com   ->  VayDNS + SOCKS tunnel
  s.example.com   ->  Slipstream + SSH tunnel
  ds.example.com  ->  DNSTT + SSH tunnel
  z.example.com   ->  NoizDNS + SSH tunnel
  vz.example.com  ->  VayDNS + SSH tunnel
EOF
    press_enter
}

help_topic_dns_records() {
    help_page "2. DNS Records (Cloudflare Setup)" <<'EOF'
# What are DNS records?
DNS records are entries that tell the internet how to
find services for your domain.

# A Record (Address Record)
Maps a name to an IP address.
We create:  ns.yourdomain.com -> your server IP
This tells the internet where your DNS server lives.

# NS Record (Name Server Record)
Delegates a subdomain to another DNS server.
We create:  t.yourdomain.com NS -> ns.yourdomain.com
This tells the internet: 'For queries about t, ask
the server at ns.yourdomain.com (your VPS).'

# Why 'DNS Only' (grey cloud)?
Cloudflare's proxy (orange cloud) intercepts traffic.
DNS tunneling requires queries to reach YOUR server
directly. If the proxy is ON, queries go to Cloudflare
instead and tunneling breaks completely.

# Why 8 subdomains?
Each tunnel needs its own subdomain so the DNS Router
can send its queries to the right tunnel:
  t   -> Slipstream + SOCKS  (fastest, QUIC-based)
  d   -> DNSTT + SOCKS       (classic, Noise protocol)
  n   -> NoizDNS + SOCKS     (DPI-resistant)
  v   -> VayDNS + SOCKS      (optimized)
  s   -> Slipstream + SSH    (SSH over DNS)
  ds  -> DNSTT + SSH         (SSH over DNSTT)
  z   -> NoizDNS + SSH       (DPI-resistant SSH)
  vz  -> VayDNS + SSH        (optimized SSH)

# Common mistakes
- Using 'tns' instead of 'ns' for the A record name
- Leaving Cloudflare proxy ON (must be grey cloud)
- Setting NS values to the IP instead of ns.domain
- Forgetting to click Save after adding records
EOF
    press_enter
}

help_topic_port53() {
    help_page "3. Port 53 & systemd-resolved" <<'EOF'
# What is port 53?
Port 53 is the standard port for all DNS traffic.
Every DNS query in the world is sent to port 53.
Censors almost never block it because it would break
DNS for everyone.

# Why do DNS tunnels need port 53?
When a DNS resolver (like 8.8.8.8) forwards a query
to your server, it always sends it to port 53 (UDP).
Your server must listen there to receive these
queries. There is no way to use a different port.

# What is systemd-resolved?
systemd-resolved is Ubuntu's built-in DNS cache. It
listens on 127.0.0.53:53 for local DNS lookups, which
stops the DNS Router from using port 53.

# Is it safe to change?
Yes. Only that local listener is switched off. Your
server keeps using the DNS servers it already uses,
and --uninstall puts the original settings back.
EOF
    press_enter
}

help_topic_dnstm() {
    help_page "4. dnstm — DNS Tunnel Manager" <<'EOF'
# What is dnstm?
A command-line tool that installs, configures, and
manages DNS tunnel servers. Handles all the complex
setup automatically.

# What is 'multi mode'?
Multi mode lets multiple tunnels share port 53 through
a DNS Router. The router reads incoming DNS queries and
routes them to the correct tunnel based on subdomain.

# What gets installed
- slipstream-server   QUIC-based tunnel binary
- dnstt-server        Classic DNS tunnel binary
- vaydns-server       Optimized DNSTT fork
- noizdns-server      DPI-resistant DNSTT fork
- SOCKS5 proxy        Built into dnstm
- systemd services    Auto-start tunnels on boot
- DNS Router          Multiplexes port 53

# How the DNS Router works
All DNS queries arrive at port 53. The router inspects
the domain name: if it's for t.example.com, it sends
the query to Slipstream. If it's for d.example.com,
it routes to DNSTT. Each tunnel decodes the data and
forwards it through the SOCKS proxy to the internet.
EOF
    press_enter
}

help_topic_ssh() {
    help_page "5. SSH Tunnel Users" <<'EOF'
# What is an SSH tunnel user?
A restricted account that can ONLY create SSH port-
forwarding tunnels. Cannot run commands, access a
shell, or browse the filesystem.

# How is it different from a regular user?
A regular user (like root) has full server access.
An SSH tunnel user can ONLY forward ports. Even if
the password is leaked, it gives no shell access.

# How Slipstream + SSH works
Client -> DNS query -> DNS resolver -> Your server
 -> Slipstream (decodes DNS) -> SSH connection
 -> SSH port forwarding (-D) -> Internet

# SSH vs SOCKS backend
SOCKS (t/d/n/v tunnels):
  - Faster, username + password are optional
  - Without a password, anyone who knows the domain
    can use your server
SSH (s/ds/z/vz tunnels):
  - Requires username + password to connect
  - Only authorized users can use it
  - Slightly slower (SSH encryption overhead)

# Username & password
- One account can be shared with ALL your users
- Keep the username simple (e.g. 'tunnel', 'vpn')
- Do NOT use your root password
- If it leaks, change it with: --users
EOF
    press_enter
}

help_topic_architecture() {
    help_page "6. Architecture & How It Works" <<'EOF'
# The Big Picture
DNS tunneling encodes your internet traffic inside DNS
queries. Since DNS is almost never blocked, it provides
a reliable channel even during internet shutdowns.

# Data Flow

  Phone (SlipNet app)
    |
    v
  DNS Query (looks like normal DNS traffic)
    |
    v
  Public DNS Resolver (8.8.8.8, 1.1.1.1, etc.)
    |
    v
  Your Server, Port 53
    |
    v
  DNS Router --+--> t, d, n, v    --> SOCKS5 proxy --+
               |                                     |
               +--> s, ds, z, vz  --> SSH server ----+
                                                     v
                                                 Internet

# Protocols
Slipstream: QUIC-based, TLS encryption, ~63 KB/s
DNSTT:      Noise protocol, Curve25519 keys, ~42 KB/s
NoizDNS:    DNSTT fork that is harder to detect (DPI)
VayDNS:     DNSTT fork tuned for speed

# Why DNS?
DNS is the internet's phone book. EVERY device needs
it to work, so censors almost never block it. By hiding
traffic inside DNS queries, you can bypass blocks that
shut down VPNs, Tor, and other tools.
EOF
    press_enter
}

help_topic_about() {
    help_page "About dnstm-setup" <<EOF
# Made By SamNet Technologies - Saman

# dnstm-setup v${VERSION}
Interactive DNS Tunnel Setup Wizard

Automates the complete setup of DNS tunnel servers
for censorship-resistant internet access. Designed
to help people in restricted regions stay connected.

# Links
dnstm-setup    github.com/SamNet-dev/dnstm-setup
dnstm          github.com/net2share/dnstm
sshtun-user    github.com/net2share/sshtun-user
SlipNet        github.com/anonvector/SlipNet

# Manual Guide (Farsi)
telegra.ph/Complete-Guide-to-Setting-Up-a-DNS-Tunnel-03-04

# Donate
www.samnet.dev/donate

# License
MIT License
EOF
    press_enter
}

show_help_menu() {
    local choice
    while true; do
        help_page "Help — Pick a Topic" <<'EOF'
1  Domains & DNS Basics
2  DNS Records (Cloudflare Setup)
3  Port 53 & systemd-resolved
4  dnstm — DNS Tunnel Manager
5  SSH Tunnel Users
6  Architecture & How It Works
7  About
EOF
        printf '\n  %sPick a topic (1-7) or Enter to go back:%s ' "$DIM" "$NC"
        read_answer choice
        case "$(trim "$choice")" in
            1) help_topic_domain ;;
            2) help_topic_dns_records ;;
            3) help_topic_port53 ;;
            4) help_topic_dnstm ;;
            5) help_topic_ssh ;;
            6) help_topic_architecture ;;
            7) help_topic_about ;;
            "")
                printf '\n'
                return 0
                ;;
            *) print_warn "Invalid choice. Please pick 1-7 or press Enter to go back." ;;
        esac
    done
}

# ─── --help ─────────────────────────────────────────────────────────────────────

show_help() {
    banner
    cat <<EOF
${BOLD}DESCRIPTION${NC}
  dnstm-setup automates the complete setup of DNS tunnel servers for
  censorship-resistant internet access. It installs and configures dnstm
  (DNS Tunnel Manager) with the Slipstream, DNSTT, NoizDNS and VayDNS
  protocols, sets up SOCKS and SSH tunnels, and tests the result.

${BOLD}PREREQUISITES${NC}
  - A VPS running Ubuntu/Debian with root access
  - A domain (Cloudflare DNS recommended)

${BOLD}USAGE${NC}
  sudo bash dnstm-setup.sh                       Run interactive setup
  sudo bash dnstm-setup.sh --manage              Management menu (all actions)

${BOLD}ACTIONS${NC} (one at a time)
  --manage               Interactive management menu
  --status               Show all tunnels, credentials, and share URLs
  --monitor              Show tunnel process stats, connections, and recent logs
  --diag                 Check binaries, services, ports, DNS, and config
  --add-tunnel           Add a single tunnel (choose transport, backend, domain)
  --remove-tunnel [tag]  Remove a tunnel (asks which one if no tag is given)
  --add-domain [domain]  Add another domain to this server (backup/fallback)
  --add-xray             Connect a 3x-ui panel or headless Xray to a DNS tunnel
  --users                Manage SSH tunnel users (add, list, update, delete)
  --harden               Repair and harden the services of an existing setup
  --cleanup              Free disk space used by logs and limit future logs
  --update               Update this script and dnstm
  --uninstall            Remove everything this script installed
  --help                 Show this help message
  --about                Show project information and credits
  --version              Show the version

${BOLD}OPTIONS${NC}
  --mtu <value>          MTU of new DNSTT/NoizDNS/VayDNS tunnels (512-1400,
                         default 1232). Use with setup, --add-tunnel,
                         --add-domain or --add-xray. To change the MTU of
                         existing tunnels, use --manage.

${BOLD}WHAT THIS SCRIPT SETS UP${NC}
  1. Slipstream + SOCKS tunnel   (fastest, ~63 KB/s)
  2. DNSTT + SOCKS tunnel        (classic, ~42 KB/s)
  3. NoizDNS + SOCKS tunnel      (DPI-resistant)
  4. VayDNS + SOCKS tunnel       (optimized)
  5. Slipstream + SSH tunnel     (SSH over DNS)
  6. DNSTT + SSH tunnel          (SSH over DNSTT)
  7. NoizDNS + SSH tunnel        (DPI-resistant SSH)
  8. VayDNS + SSH tunnel         (optimized SSH)
  9. SOCKS5 proxy                (built into dnstm)
  10. SSH tunnel user            (optional)

${BOLD}CLIENT APP${NC}
  SlipNet (Android): https://github.com/anonvector/SlipNet/releases

EOF
}

# ─── --about ────────────────────────────────────────────────────────────────────

show_about() {
    banner
    cat <<EOF
${BOLD}ABOUT${NC}

  dnstm-setup is an interactive installer for DNS tunnel servers.
  It provides a guided, step-by-step setup process with colored
  output, progress tracking, and automated verification.

${BOLD}HOW DNS TUNNELING WORKS${NC}

  DNS tunneling encodes data inside DNS queries and responses.
  Since DNS is almost never blocked (even during internet shutdowns),
  it provides a reliable channel for internet access. Your traffic
  flows through public DNS resolvers to your tunnel server, which
  decodes it and forwards it to the internet.

    Client (SlipNet)
      --> DNS Query
        --> Public Resolver (8.8.8.8)
          --> Your Server (Port 53)
            --> DNS Router
              --> Tunnel --> Internet

${BOLD}SUPPORTED PROTOCOLS${NC}

  Slipstream  QUIC-based DNS tunnel with TLS encryption (~63 KB/s)
  DNSTT       Classic DNS tunnel using the Noise protocol (~42 KB/s)
  NoizDNS     DNSTT fork that is harder to detect (DPI-resistant)
  VayDNS      DNSTT fork tuned for speed

${BOLD}RELATED PROJECTS${NC}

  dnstm          https://github.com/net2share/dnstm
  sshtun-user    https://github.com/net2share/sshtun-user
  SlipNet        https://github.com/anonvector/SlipNet/releases

${BOLD}LICENSE${NC}

  MIT License

${BOLD}AUTHOR${NC}

  Made By SamNet Technologies - Saman
  https://github.com/SamNet-dev

EOF
}

# ─── System Helpers ────────────────────────────────────────────────────────────

have() { command -v "$1" >/dev/null 2>&1; }

require_root() {
    [[ $EUID -eq 0 ]] && return 0
    print_fail "Not running as root. Please run with: ${SELF_CMD}${1:+ $1}"
    exit 1
}

require_dnstm() {
    have dnstm && return 0
    print_fail "dnstm is not installed. Run the full setup first: ${SELF_CMD}"
    exit 1
}

# ver_ge <a> <b> - true if version a >= b
ver_ge() { printf '%s\n%s\n' "$2" "$1" | sort -VC 2>/dev/null; }

unit_exists() { systemctl cat "$1" >/dev/null 2>&1; }
unit_active() { systemctl is-active --quiet "$1" 2>/dev/null; }

# unit_stays_up <unit> [seconds] - active now and not restarting in a loop
unit_stays_up() {
    local i before after
    before=$(systemctl show -p NRestarts --value "$1" 2>/dev/null)
    for ((i = 0; i < ${2:-3}; i++)); do
        sleep 1
        unit_active "$1" || return 1
    done
    after=$(systemctl show -p NRestarts --value "$1" 2>/dev/null)
    [[ "$before" == "$after" ]]
}

# apt_install <package>...
apt_install() {
    local log
    if ! have apt-get; then
        print_fail "Please install these packages yourself, then run this again: $*"
        return 1
    fi
    log=$(DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a apt-get -o DPkg::Lock::Timeout=180 install -y -qq "$@" </dev/null 2>&1) && return 0
    DEBIAN_FRONTEND=noninteractive apt-get -o DPkg::Lock::Timeout=180 update -qq </dev/null >/dev/null 2>&1
    log=$(DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a apt-get -o DPkg::Lock::Timeout=180 install -y -qq "$@" </dev/null 2>&1) && return 0
    show_tail "$log"
    return 1
}

# ensure_tool <command> <package> [other package name]
ensure_tool() {
    have "$1" && return 0
    print_info "Installing $2..."
    apt_install "$2" >/dev/null || { [[ -n "${3:-}" ]] && apt_install "$3" >/dev/null; }
    hash -r
    if have "$1"; then
        print_ok "Installed $2"
        return 0
    fi
    print_fail "Could not install $2. Install it with: apt-get install $2"
    return 1
}

is_ipv4() {
    local o
    [[ "$1" =~ ^([0-9]{1,3})\.([0-9]{1,3})\.([0-9]{1,3})\.([0-9]{1,3})$ ]] || return 1
    for o in "${BASH_REMATCH[@]:1}"; do ((10#$o <= 255)) || return 1; done
}

# detect_server_ip - sets SERVER_IP, empty if unknown
detect_server_ip() {
    local url ip
    is_ipv4 "$SERVER_IP" && return 0
    SERVER_IP=""
    for url in https://api.ipify.org https://ifconfig.me/ip https://icanhazip.com; do
        ip=$(curl -4 -fsS --max-time 6 "$url" 2>/dev/null | tr -d '[:space:]')
        if is_ipv4 "$ip"; then
            SERVER_IP="$ip"
            return 0
        fi
    done
    return 1
}

need_server_ip() {
    if detect_server_ip; then
        print_ok "Server IP: ${SERVER_IP}"
        return 0
    fi
    print_warn "Could not detect the server's public IP"
    while true; do
        ask SERVER_IP "Enter your server's public IPv4 address"
        is_ipv4 "$SERVER_IP" && return 0
        print_fail "That is not an IPv4 address. Please try again."
    done
}

detect_architecture() {
    case "$(uname -m)" in
        x86_64 | amd64) echo "amd64" ;;
        i?86) echo "386" ;;
        aarch64 | arm64) echo "arm64" ;;
        armv7*) echo "armv7" ;;
        *) return 1 ;;
    esac
}

is_elf() { [[ "$(head -c 4 "$1" 2>/dev/null | od -An -tx1 | tr -d ' \n')" == "7f454c46" ]]; }

# runs_here <binary> - false if this system cannot execute it at all
runs_here() {
    local rc=0
    timeout 10 "$1" --help </dev/null >/dev/null 2>&1 || rc=$?
    ((rc != 126 && rc != 127 && rc < 129))
}

# fetch <url> <file>
fetch() {
    curl -fsSL --retry 2 --connect-timeout 10 --max-time 300 -o "$2" "$1" 2>/dev/null && [[ -s "$2" ]]
}

# fetch_binary <destination> <url>... - replaces the destination only after the
# new file was downloaded completely and has been shown to run.
fetch_binary() {
    local dest="$1" tmp url
    shift
    tmp=$(mktemp "${dest}.new.XXXXXX") || return 1
    for url in "$@"; do
        if fetch "$url" "$tmp" && is_elf "$tmp" && chmod 755 "$tmp" && runs_here "$tmp"; then
            mv -f "$tmp" "$dest" && return 0
        fi
    done
    rm -f "${tmp:?}"
    return 1
}

# write_if_changed <file> <mode> - from standard input. Returns 0 if the file
# was changed, 1 if it already had this content, 2 on error.
write_if_changed() {
    local dir tmp
    dir=$(dirname "$1")
    mkdir -p "$dir" || return 2
    tmp=$(mktemp "${dir}/.dnstm-setup.XXXXXX") || return 2
    if ! cat >"$tmp" || ! chmod "$2" "$tmp"; then
        rm -f "${tmp:?}"
        return 2
    fi
    if cmp -s "$tmp" "$1"; then
        rm -f "${tmp:?}"
        return 1
    fi
    if ! mv -f "$tmp" "$1"; then
        rm -f "${tmp:?}"
        return 2
    fi
}

# random_text <length> - letters and digits
random_text() {
    local s=""
    while ((${#s} < $1)); do
        s+=$(head -c 256 /dev/urandom | LC_ALL=C tr -dc 'A-Za-z0-9')
    done
    printf '%s' "${s:0:$1}"
}

port_in_use() { [[ -n "$(ss -H -tln "sport = :$1" 2>/dev/null)" ]]; }

# tcp_open <port> - something on 127.0.0.1 accepts connections
tcp_open() { timeout 3 bash -c "exec 3<>/dev/tcp/127.0.0.1/$1" 2>/dev/null; }

# ─── Names ─────────────────────────────────────────────────────────────────────

# normalize_domain <text>
normalize_domain() {
    local d
    d=$(trim "$1")
    d="${d,,}"
    d="${d#http://}"
    d="${d#https://}"
    d="${d%%/*}"
    d="${d%%:*}"
    d="${d#\*.}"
    printf '%s' "${d%.}"
}

# valid_domain <domain> - at least two labels, not an IP address, and short
# enough to leave room for tunnel data in a DNS name (255 bytes at most)
valid_domain() {
    [[ ${#1} -le 100 ]] || return 1
    [[ "$1" =~ ^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+([a-z]{2,63}|xn--[a-z0-9-]{1,58}[a-z0-9])$ ]]
}

normalize_tag() {
    local t
    t=$(trim "$1")
    t="${t,,}"
    printf '%s' "${t//_/-}"
}

valid_tag() {
    [[ ${#1} -ge 3 && ${#1} -le 63 && "$1" =~ ^[a-z][a-z0-9]*(-[a-z0-9]+)*$ ]]
}

parse_mtu() {
    [[ "$1" =~ ^[0-9]{1,5}$ ]] || return 1
    local n=$((10#$1))
    ((n >= 512 && n <= 1400)) || return 1
    printf '%s' "$n"
}

# ask_domain <question> [default] - sets DOMAIN
ask_domain() {
    while true; do
        ask DOMAIN "$1" "${2:-}"
        DOMAIN=$(normalize_domain "$DOMAIN")
        if [[ -z "$DOMAIN" ]]; then
            print_fail "Domain cannot be empty. Please try again."
        elif valid_domain "$DOMAIN"; then
            return 0
        else
            print_fail "'${DOMAIN}' is not a valid domain name (example: example.com). Please try again."
        fi
    done
}

# ─── dnstm ─────────────────────────────────────────────────────────────────────

# dn <arguments>... - dnstm without questions, colors or a terminal to wait for
dn() { TERM=dumb NO_COLOR=1 timeout --kill-after=5 "${DN_TIMEOUT:-90}" dnstm "$@" </dev/null; }

dnstm_version() {
    local out
    out=$(DN_TIMEOUT=10 dn --version 2>/dev/null)
    [[ "$out" =~ v?([0-9]+\.[0-9]+\.[0-9]+) ]] && printf '%s' "${BASH_REMATCH[1]}"
}

dnstm_is_current() { ver_ge "$(dnstm_version)" "$DNSTM_MIN"; }

# Tunnels, in the order dnstm lists them. Filled by load_tunnels.
TAGS=()
declare -A T_KIND=() T_BACKEND=() T_PORT=() T_DOMAIN=() T_STATUS=() T_DEFAULT=()
LIST_ERROR=""

single_mode() { [[ "$(DN_TIMEOUT=20 dn router mode 2>/dev/null)" == *[Ss]ingle* ]]; }

# want_multi_mode - in single-tunnel mode a new tunnel would never run
want_multi_mode() {
    local out
    single_mode || return 0
    print_warn "dnstm is in single-tunnel mode: only one tunnel can run at a time."
    if ! confirm "Switch to multi-tunnel mode? All tunnels then run" "y"; then
        print_info "Nothing changed."
        return 1
    fi
    if ! out=$(DN_TIMEOUT=120 dn router mode multi 2>&1); then
        print_fail "Could not switch dnstm to multi-tunnel mode:"
        show_tail "$out"
        return 1
    fi
    refresh_noiz_tunnels
    print_ok "Switched dnstm to multi-tunnel mode"
    printf '\n'
    load_tunnels
}

# load_tunnels - reads "dnstm tunnel list". Returns 1 if that command fails.
load_tunnels() {
    local out line in_table=false tag transport backend port domain status mark
    TAGS=()
    T_KIND=() T_BACKEND=() T_PORT=() T_DOMAIN=() T_STATUS=() T_DEFAULT=()
    LIST_ERROR=""
    if ! out=$(DN_TIMEOUT=30 dn tunnel list 2>&1); then
        LIST_ERROR="$out"
        return 1
    fi
    while IFS= read -r line; do
        if [[ "$line" == -----* ]]; then
            in_table=true
            continue
        fi
        [[ "$in_table" == true ]] || continue
        read -r tag transport backend port domain status mark <<<"$line"
        [[ -n "${status:-}" ]] || continue
        TAGS+=("$tag")
        T_BACKEND[$tag]="$backend"
        T_PORT[$tag]="$port"
        T_DOMAIN[$tag]="${domain,,}"
        T_STATUS[$tag]="$status"
        T_DEFAULT[$tag]="${mark:-}"
        T_KIND[$tag]=$(tunnel_kind "$tag" "$transport" "$backend")
    done <<<"$out"
    return 0
}

dropin_dir() { printf '%s/dnstm-%s.service.d' "$UNIT_DIR" "$1"; }

# tunnel_kind <tag> <transport> <backend> - slip, dnstt, noiz, vay or xray.
# dnstm knows NoizDNS and Xray tunnels as plain DNSTT tunnels.
tunnel_kind() {
    local dir
    dir=$(dropin_dir "$1")
    case "${2,,}" in
        slipstream*) echo slip ;;
        vaydns) echo vay ;;
        *)
            if [[ "$3" == xray-* || -f "${XRAY_CONF_DIR}/$1.conf" || -f "${dir}/10-xray-upstream.conf" ]]; then
                echo xray
            elif [[ -f "${dir}/10-noizdns-binary.conf" || "$1" == noiz* ]]; then
                echo noiz
            elif [[ -f "${dir}/10-vaydns-binary.conf" ]]; then
                echo vay
            else
                echo dnstt
            fi
            ;;
    esac
}

kind_name() {
    case "$1" in
        slip) echo "Slipstream" ;;
        dnstt) echo "DNSTT" ;;
        noiz) echo "NoizDNS" ;;
        vay) echo "VayDNS" ;;
        xray) echo "Xray" ;;
    esac
}

tag_exists() { [[ -n "${T_KIND[$1]:-}" ]]; }

# tag_for_domain <domain> - prints the tag of the tunnel on that domain
tag_for_domain() {
    local tag
    for tag in "${TAGS[@]}"; do
        if [[ "${T_DOMAIN[$tag]}" == "$1" ]]; then
            printf '%s' "$tag"
            return 0
        fi
    done
    return 1
}

tunnel_pubkey() { cat "${DNSTM_DIR}/tunnels/$1/server.pub" 2>/dev/null | tr -d '[:space:]'; }

print_tunnel_table() {
    local tag color
    if ((${#TAGS[@]} == 0)); then
        print_warn "No tunnels found"
        return 0
    fi
    printf '  %s%-18s %-11s %-12s %-6s %-28s %s%s\n' "$BOLD" "TAG" "TRANSPORT" "BACKEND" "PORT" "DOMAIN" "STATUS" "$NC"
    for tag in "${TAGS[@]}"; do
        color="$RED"
        [[ "${T_STATUS[$tag]}" == Running* ]] && color="$GREEN"
        printf '  %-18s %-11s %-12s %-6s %-28s %s%s%s %s\n' "$tag" "$(kind_name "${T_KIND[$tag]}")" \
            "${T_BACKEND[$tag]}" "${T_PORT[$tag]}" "${T_DOMAIN[$tag]}" "$color" "${T_STATUS[$tag]}" "$NC" "${T_DEFAULT[$tag]}"
    done
}

# load_tunnels_or_explain - for actions that need the tunnel list
load_tunnels_or_explain() {
    load_tunnels && return 0
    print_fail "Could not read the tunnel list from dnstm:"
    show_tail "$LIST_ERROR"
    print_info "Check: ${SELF_CMD} --diag"
    return 1
}

# ─── SOCKS Proxy ───────────────────────────────────────────────────────────────
#
# dnstm 0.8 and later has its own SOCKS proxy (dnstm-socks.service). Older
# versions install microsocks.

SOCKS_PORT="" SOCKS_AUTH=false SOCKS_USER="" SOCKS_PASS=""

# detect_socks - returns 1 if there is no SOCKS proxy
detect_socks() {
    local out
    SOCKS_PORT="" SOCKS_AUTH=false SOCKS_USER="" SOCKS_PASS=""
    out=$(DN_TIMEOUT=20 dn backend status -t socks 2>/dev/null) || return 1
    [[ "$out" =~ Address:[[:space:]]*[0-9.]+:([0-9]+) ]] && SOCKS_PORT="${BASH_REMATCH[1]}"
    if grep -qE '^[[:space:]]*Status:[[:space:]]+Enabled' <<<"$out"; then
        SOCKS_AUTH=true
        SOCKS_USER=$(sed -n 's/^[[:space:]]*User:[[:space:]]*//p' <<<"$out")
        SOCKS_PASS=$(sed -n 's/^[[:space:]]*Password:[[:space:]]*//p' <<<"$out")
    fi
    [[ -n "$SOCKS_PORT" ]]
}

# socks_request <with|without> - prints the IP address seen through the proxy
socks_request() {
    local conf auth=""
    if [[ "$1" == with && "$SOCKS_AUTH" == true ]]; then
        auth="${SOCKS_USER}:${SOCKS_PASS}"
        auth="${auth//%/%25}" # curl decodes these
        auth="${auth//\\/\\\\}"
        auth="proxy-user = \"${auth//\"/\\\"}\""
    fi
    local url ip
    for url in https://api.ipify.org https://icanhazip.com; do
        conf=$(printf 'url = "%s"\nsocks5-hostname = "127.0.0.1:%s"\n%s\n' "$url" "$SOCKS_PORT" "$auth")
        ip=$(curl -4 -fsS --max-time 12 -K - <<<"$conf" 2>/dev/null | tr -d '[:space:]')
        if is_ipv4 "$ip"; then
            printf '%s' "$ip"
            return 0
        fi
    done
    return 1
}

valid_socks_user() { [[ "$1" =~ ^[A-Za-z0-9._-]{1,64}$ ]]; }

valid_socks_pass() {
    # "|" separates the fields of a slipnet:// link
    [[ ${#1} -ge 1 && ${#1} -le 128 && "$1" != *"|"* ]] || return 1
    local LC_ALL=C
    if dnstm_is_current; then
        [[ "$1" != *[!\ -~]* && "$1" != *" "* && "$1" != -* ]]
    else
        [[ "$1" =~ ^[A-Za-z0-9][A-Za-z0-9._~-]*$ ]]
    fi
}

# set_socks_login <user> <password>
set_socks_login() {
    local out rc=0
    if [[ "$(dn backend auth --help 2>&1)" == *--password-stdin* ]]; then
        out=$(TERM=dumb timeout --kill-after=5 60 dnstm backend auth -t socks -u "$1" --password-stdin <<<"$2" 2>&1) || rc=$?
    else
        out=$(dn backend auth -t socks -u "$1" -p "$2" 2>&1) || rc=$?
    fi
    detect_socks
    if ((rc != 0)) || [[ "$SOCKS_AUTH" != true || "$SOCKS_USER" != "$1" || "$SOCKS_PASS" != "$2" ]]; then
        print_fail "dnstm did not accept the SOCKS login:"
        show_tail "$out"
        return 1
    fi
    print_ok "SOCKS5 authentication enabled (user: $1)"
}

disable_socks_login() {
    local out rc=0
    out=$(dn backend auth -t socks --disable 2>&1) || rc=$?
    detect_socks
    if ((rc != 0)) || [[ "$SOCKS_AUTH" == true ]]; then
        print_fail "Could not turn off SOCKS authentication:"
        show_tail "$out"
        return 1
    fi
    print_ok "SOCKS5 proxy works without a password"
}

# ask_socks_login - asks for user and password and sets them
ask_socks_login() {
    local user pass
    while true; do
        ask user "Enter SOCKS5 proxy username" "proxy"
        valid_socks_user "$user" && break
        print_fail "Use only letters, digits, dot, dash and underscore."
    done
    while true; do
        ask pass "Enter SOCKS5 proxy password (leave blank to generate one)"
        if [[ -z "$pass" ]]; then
            pass=$(random_text 16)
            print_ok "Generated password: ${GREEN}${pass}${NC}"
        fi
        valid_socks_pass "$pass" && break
        if dnstm_is_current; then
            print_fail "Use 1-128 printable characters, no spaces, no |, and no dash at the start."
        else
            print_fail "This dnstm version accepts only letters, digits, dot, dash, underscore and ~."
        fi
    done
    set_socks_login "$user" "$pass"
}

do_configure_socks_auth() {
    local choice ip
    banner
    require_root --manage
    require_dnstm
    print_header "SOCKS5 Proxy Authentication"
    if ! detect_socks; then
        print_fail "The SOCKS proxy of dnstm was not found. Run: ${SELF_CMD} --diag"
        return 1
    fi
    if [[ "$SOCKS_AUTH" == true ]]; then
        printf '  Current login:  %s%s%s / %s%s%s\n\n' "$GREEN" "$SOCKS_USER" "$NC" "$GREEN" "$SOCKS_PASS" "$NC"
    else
        printf '  Current login:  %snone (anyone who knows the domain can use the proxy)%s\n\n' "$YELLOW" "$NC"
    fi
    printf '  %s1)%s  Set username and password\n' "$BOLD" "$NC"
    printf '  %s2)%s  Disable authentication\n' "$BOLD" "$NC"
    printf '  %s0)%s  Cancel\n\n' "$BOLD" "$NC"
    ask choice "Select (0-2)" "0"
    case "$choice" in
        1) ask_socks_login || return 1 ;;
        2) disable_socks_login || return 1 ;;
        *)
            print_info "Nothing changed."
            return 0
            ;;
    esac
    refresh_noiz_tunnels
    if ip=$(socks_request with); then
        print_ok "The proxy works (exit IP: ${ip})"
    else
        print_warn "The login was saved, but a test request through the proxy failed. Run: ${SELF_CMD} --diag"
    fi
    print_warn "Old share links no longer work. Get the new ones with: ${SELF_CMD} --status"
}

# ─── Share Links ───────────────────────────────────────────────────────────────

# slipnet_url <type> <domain> <pubkey> <ssh user> <ssh pass> <socks user> <socks pass>
# SlipNet profile format, version 16.
slipnet_url() {
    local type="$1" domain="$2" pubkey="$3" ssh_user="$4" ssh_pass="$5" socks_user="$6" socks_pass="$7"
    local ssh_enabled=0 data
    [[ -n "$ssh_user" ]] && ssh_enabled=1
    data="16|${type}|${domain}|${domain}|8.8.8.8:53:0|0|5000|bbr|1080|127.0.0.1|0|${pubkey}|${socks_user}|${socks_pass}|${ssh_enabled}|${ssh_user}|${ssh_pass}|22|0|127.0.0.1|0||udp|password|||0|0|443|||0||0|0|"
    printf 'slipnet://%s' "$(printf '%s' "$data" | base64 -w0)"
}

# load_ssh_credentials - sets SSH_USER and SSH_PASS from the last setup
load_ssh_credentials() {
    local line=""
    [[ -r "$SSH_CRED_FILE" ]] || return 1
    IFS= read -r line <"$SSH_CRED_FILE"
    [[ "$line" == *:* ]] || return 1
    SSH_USER="${line%%:*}"
    SSH_PASS="${line#*:}"
    [[ -n "$SSH_USER" && -n "$SSH_PASS" ]]
}

save_ssh_credentials() {
    printf '%s:%s\n' "$1" "$2" | write_if_changed "$SSH_CRED_FILE" 600
    (($? != 2)) || print_warn "Could not save the SSH login in ${SSH_CRED_FILE}"
}

# tunnel_slipnet_url <tag> - uses SSH_USER, SSH_PASS and the detected SOCKS login
tunnel_slipnet_url() {
    local kind="${T_KIND[$1]}" domain="${T_DOMAIN[$1]}" key="" su="" sp="" type
    case "$kind" in
        slip) type="ss" ;;
        noiz) type="sayedns" ;;
        *) type="dnstt" ;; # VayDNS tunnels run in DNSTT-compatible mode
    esac
    if [[ "$kind" != slip ]]; then
        key=$(tunnel_pubkey "$1")
        [[ -n "$key" ]] || return 1
    fi
    if [[ "${T_BACKEND[$1]}" == ssh ]]; then
        [[ -n "$SSH_USER" && -n "$SSH_PASS" ]] || return 1
        [[ "$type" == ss ]] && type="slipstream"
        slipnet_url "${type}_ssh" "$domain" "$key" "$SSH_USER" "$SSH_PASS" "" ""
        return
    fi
    if [[ "$kind" != xray && "$SOCKS_AUTH" == true ]]; then
        su="$SOCKS_USER" sp="$SOCKS_PASS"
    fi
    slipnet_url "$type" "$domain" "$key" "" "" "$su" "$sp"
}

# tunnel_dnst_url <tag>
tunnel_dnst_url() {
    if [[ "${T_BACKEND[$1]}" == ssh ]]; then
        [[ -n "$SSH_USER" && -n "$SSH_PASS" ]] || return 1
        if [[ "$(dn tunnel share --help 2>&1)" == *--password-stdin* ]]; then
            TERM=dumb timeout 20 dnstm tunnel share -t "$1" --user "$SSH_USER" --password-stdin <<<"$SSH_PASS" 2>/dev/null
        else
            DN_TIMEOUT=20 dn tunnel share -t "$1" --user "$SSH_USER" --password "$SSH_PASS" 2>/dev/null
        fi
    else
        DN_TIMEOUT=20 dn tunnel share -t "$1" 2>/dev/null
    fi | grep -m1 '^dnst://'
}

# print_share_links <tag>... - needs load_tunnels, detect_socks and the SSH login
print_share_links() {
    local tag url missing_ssh=()
    (($# > 0)) || return 0
    print_section "Share URLs — slipnet:// (for SlipNet app)"
    for tag in "$@"; do
        if [[ "${T_BACKEND[$tag]}" == ssh && (-z "$SSH_USER" || -z "$SSH_PASS") ]]; then
            missing_ssh+=("$tag")
        elif url=$(tunnel_slipnet_url "$tag"); then
            printf '  %s%s%s (%s)\n  %s\n\n' "$GREEN" "$tag" "$NC" "${T_DOMAIN[$tag]}" "$url"
        else
            print_warn "${tag}: no public key found, cannot make a link"
        fi
    done
    if ((${#missing_ssh[@]} > 0)); then
        print_warn "No link for ${missing_ssh[*]}: the SSH login is not known."
        print_info "Create an SSH user or show links for one with: ${SELF_CMD} --users"
        printf '\n'
    fi
    print_section "Share URLs — dnst:// (for dnstc CLI)"
    for tag in "$@"; do
        [[ "${T_KIND[$tag]}" == xray ]] && continue
        [[ "${T_BACKEND[$tag]}" == ssh && (-z "$SSH_USER" || -z "$SSH_PASS") ]] && continue
        if url=$(tunnel_dnst_url "$tag"); then
            printf '  %s%s%s\n  %s\n\n' "$GREEN" "$tag" "$NC" "$url"
        else
            print_warn "${tag}: dnstm did not return a share URL"
        fi
    done
}

print_public_keys() {
    local tag key shown=false
    for tag in "$@"; do
        [[ "${T_KIND[$tag]}" == slip ]] && continue
        key=$(tunnel_pubkey "$tag")
        [[ -n "$key" ]] || continue
        [[ "$shown" == true ]] || print_section "Public Keys"
        shown=true
        printf '  %s%-14s%s %s\n' "$GREEN" "$tag" "$NC" "$key"
    done
    [[ "$shown" == true ]] && printf '\n'
    return 0
}

print_socks_login() {
    print_section "SOCKS Proxy Authentication"
    if [[ "$SOCKS_AUTH" == true ]]; then
        printf '  Username:  %s%s%s\n' "$GREEN" "$SOCKS_USER" "$NC"
        printf '  Password:  %s%s%s\n\n' "$GREEN" "$SOCKS_PASS" "$NC"
    else
        printf '  %sNo authentication — anyone who knows a SOCKS tunnel domain can use it%s\n\n' "$YELLOW" "$NC"
    fi
}

print_resolvers() {
    print_section "DNS Resolvers (use in SlipNet)"
    cat <<'EOF'
  8.8.8.8:53        (Google)
  1.1.1.1:53        (Cloudflare)
  9.9.9.9:53        (Quad9)
  208.67.222.222:53 (OpenDNS)
  94.140.14.14:53   (AdGuard)
  185.228.168.9:53  (CleanBrowsing)

EOF
}

# ─── DNS Of This Server ────────────────────────────────────────────────────────

write_static_resolv_conf() {
    chattr -i /etc/resolv.conf 2>/dev/null
    rm -f /etc/resolv.conf
    printf 'nameserver 8.8.8.8\nnameserver 1.1.1.1\n' >/etc/resolv.conf
}

# Runs on every exit. Only acts if this run changed the DNS settings.
cleanup_on_exit() {
    if [[ "$DNS_TOUCHED" == true ]] && ! grep -q '^nameserver' /etc/resolv.conf 2>/dev/null; then
        write_static_resolv_conf
    fi
    [[ -z "${XUI_JAR:-}" ]] || rm -f "$XUI_JAR"
}
trap cleanup_on_exit EXIT

# dns_works - asks the servers in /etc/resolv.conf, not systemd-resolved
dns_works() {
    local name
    for name in github.com cloudflare.com; do
        timeout 12 getent -s dns hosts "$name" >/dev/null 2>&1 && return 0
    done
    return 1
}

# save_dns_state - once, so that --uninstall can restore the original
save_dns_state() {
    [[ -f "${STATE_DIR}/dns-saved" ]] && return 0
    mkdir -p "$STATE_DIR" && chmod 700 "$STATE_DIR" || return 1
    rm -f "${STATE_DIR:?}/resolv.conf"
    if [[ -f /etc/resolv.conf.dnstm-backup && -f "$RESOLVED_DROPIN" ]]; then
        # Set up by an earlier version, which replaced a link to systemd-resolved
        ln -s /run/systemd/resolve/stub-resolv.conf "${STATE_DIR}/resolv.conf"
    elif [[ -e /etc/resolv.conf || -L /etc/resolv.conf ]]; then
        cp -a /etc/resolv.conf "${STATE_DIR}/resolv.conf" || return 1
    fi
    systemctl is-enabled systemd-resolved.service >"${STATE_DIR}/resolved-enabled" 2>/dev/null
    : >"${STATE_DIR}/dns-saved"
}

# release_stub_listener - stops systemd-resolved from using port 53, and keeps
# the DNS servers this server already uses
release_stub_listener() {
    save_dns_state || {
        print_fail "Could not save the current DNS settings in ${STATE_DIR}"
        return 1
    }
    DNS_TOUCHED=true
    printf '[Resolve]\nDNSStubListener=no\n' | write_if_changed "$RESOLVED_DROPIN" 644
    systemctl restart systemd-resolved.service 2>/dev/null
    sleep 1
    if [[ -s /run/systemd/resolve/resolv.conf ]] && grep -q '^nameserver' /run/systemd/resolve/resolv.conf; then
        chattr -i /etc/resolv.conf 2>/dev/null
        ln -sfn /run/systemd/resolve/resolv.conf /etc/resolv.conf
    fi
    if ! dns_works; then
        print_warn "The DNS servers of this network do not answer; using 8.8.8.8 and 1.1.1.1"
        write_static_resolv_conf
        dns_works || {
            print_fail "No DNS server answers without systemd-resolved. Putting the DNS settings back:"
            restore_dns_state
            rm -f "${STATE_DIR:?}/dns-saved"
            print_info "Allow outgoing DNS (port 53) in the network of this server, then run this again."
            return 1
        }
    fi
    print_ok "systemd-resolved no longer uses port 53"
}

restore_dns_state() {
    local had_dropin=false enabled=""
    [[ -f "$RESOLVED_DROPIN" ]] && had_dropin=true
    if [[ "$had_dropin" == false && ! -f "${STATE_DIR}/dns-saved" ]]; then
        return 0 # never changed by this script
    fi
    save_dns_state
    rm -f /etc/systemd/resolved.conf.d/10-dnstm-no-stub.conf
    rmdir /etc/systemd/resolved.conf.d 2>/dev/null
    enabled=$(cat "${STATE_DIR}/resolved-enabled" 2>/dev/null)
    if [[ "$enabled" != disabled && "$enabled" != masked ]] && unit_exists systemd-resolved.service; then
        systemctl enable systemd-resolved.service >/dev/null 2>&1
        systemctl restart systemd-resolved.service 2>/dev/null
        sleep 1
    fi
    DNS_TOUCHED=true
    if [[ -e "${STATE_DIR}/resolv.conf" || -L "${STATE_DIR}/resolv.conf" ]]; then
        chattr -i /etc/resolv.conf 2>/dev/null
        rm -f /etc/resolv.conf
        cp -a "${STATE_DIR}/resolv.conf" /etc/resolv.conf
    fi
    rm -f /etc/resolv.conf.dnstm-backup
    if dns_works; then
        print_ok "Restored the original DNS settings"
    else
        write_static_resolv_conf
        print_warn "The original DNS settings do not work; /etc/resolv.conf now uses 8.8.8.8 and 1.1.1.1"
    fi
}

# port53_users - names of the programs that listen on UDP port 53
port53_users() {
    ss -H -ulnp 'sport = :53' 2>/dev/null | grep -oE '\(\("[^"]+"' | tr -d '("' | sort -u | paste -sd' '
}

# ─── Server Programs ───────────────────────────────────────────────────────────

ensure_noizdns_binary() {
    local arch
    if [[ -x "$NOIZDNS_BIN" ]] && is_elf "$NOIZDNS_BIN" && runs_here "$NOIZDNS_BIN"; then
        return 0
    fi
    arch=$(detect_architecture) || return 1
    [[ "$arch" == armv7 ]] && arch="arm"
    print_info "Downloading NoizDNS server (DPI-resistant tunnel)..."
    if fetch_binary "$NOIZDNS_BIN" "${NOIZDNS_RELEASE_URL}/noizdns-server-linux-${arch}" \
        "${NOIZDNS_RAW_URL}/dnstt-server-linux-${arch}"; then
        print_ok "NoizDNS server installed"
        return 0
    fi
    print_warn "Could not download the NoizDNS server"
    return 1
}

# install_dnstm_binary - puts the latest dnstm in place after checking its hash
install_dnstm_binary() {
    local arch tmp sum
    arch=$(detect_architecture) || {
        print_fail "dnstm is not available for this processor ($(uname -m))"
        return 1
    }
    tmp=$(mktemp "${BIN_DIR}/dnstm.new.XXXXXX") || return 1
    print_info "Downloading dnstm for ${arch}..."
    if ! fetch "${DNSTM_RELEASE_URL}/dnstm-linux-${arch}" "$tmp"; then
        rm -f "${tmp:?}"
        print_fail "Could not download dnstm from GitHub. Check the network and try again."
        return 1
    fi
    sum=$(curl -fsSL --max-time 30 "${DNSTM_RELEASE_URL}/dnstm-linux-${arch}.sha256" 2>/dev/null | awk '{print $1; exit}')
    if [[ -n "$sum" && "$sum" != "$(sha256sum "$tmp" | awk '{print $1}')" ]]; then
        rm -f "${tmp:?}"
        print_fail "The downloaded dnstm does not match its checksum. Please try again."
        return 1
    fi
    chmod 755 "$tmp"
    if ! is_elf "$tmp" || ! runs_here "$tmp"; then
        rm -f "${tmp:?}"
        print_fail "The downloaded dnstm does not run on this system"
        return 1
    fi
    mv -f "$tmp" "${BIN_DIR}/dnstm" || return 1
    hash -r
    print_ok "Installed dnstm $(dnstm_version)"
}

# damaged_programs - programs of dnstm that are there but cannot run
damaged_programs() {
    local bin file
    for bin in dnstm dnstt-server slipstream-server vaydns-server sshtun-user noizdns-server; do
        file="${BIN_DIR}/${bin}"
        [[ -e "$file" ]] || continue
        [[ -x "$file" ]] && is_elf "$file" && runs_here "$file" && continue
        printf '%s\n' "$bin"
    done
}

# restore_programs - replaces damaged programs
restore_programs() {
    local bad bin out
    bad=$(damaged_programs)
    [[ -n "$bad" ]] || return 0
    print_warn "Damaged programs: $(paste -sd' ' <<<"$bad")"
    if [[ $'\n'"$bad"$'\n' == *$'\ndnstm\n'* ]]; then
        install_dnstm_binary || return 1
    fi
    dnstm_is_current || update_dnstm || return 1
    for bin in $bad; do
        [[ "$bin" == dnstm ]] || rm -f "${BIN_DIR:?}/${bin:?}"
    done
    if [[ "$bad" == *noizdns-server* ]]; then
        ensure_noizdns_binary || return 1
    fi
    # dnstm downloads the programs that are missing and keeps everything else
    if ! out=$(DN_TIMEOUT=900 dn install --force 2>&1); then
        print_fail "Could not restore the programs:"
        show_tail "$out" 10
        return 1
    fi
    for bin in $bad; do
        [[ -x "${BIN_DIR}/${bin}" ]] && continue
        print_fail "Could not download ${bin}. Check the network and run: ${SELF_CMD} --harden"
        return 1
    done
    print_ok "Restored: $(paste -sd' ' <<<"$bad")"
}

# start_stopped_services - starts enabled units that do not run
start_stopped_services() {
    local unit stopped=()
    for unit in $(service_units); do
        [[ "$(systemctl is-enabled "$unit" 2>/dev/null)" == enabled ]] || continue
        unit_active "$unit" || stopped+=("$unit")
    done
    ((${#stopped[@]} > 0)) || return 0
    systemctl reset-failed "${stopped[@]}" 2>/dev/null
    systemctl restart "${stopped[@]}" 2>/dev/null
    sleep 3
    for unit in "${stopped[@]}"; do
        unit_active "$unit" && print_ok "Started ${unit%.service}"
    done
}

# update_dnstm - updates dnstm and the tunnel servers it manages
update_dnstm() {
    local before after out rc=0 round
    before=$(dnstm_version)
    # An old dnstm only replaces itself. The new one then upgrades the rest.
    for round in 1 2; do
        print_info "Updating dnstm and its tunnel servers (step ${round} of 2, can take a few minutes)..."
        out=$(DN_TIMEOUT=900 dn update --force 2>&1) || rc=$?
        if ((rc != 0)); then
            print_fail "dnstm update failed:"
            show_tail "$out" 10
            return 1
        fi
    done
    after=$(dnstm_version)
    if [[ "$before" != "$after" ]]; then
        DN_TIMEOUT=180 dn router restart >/dev/null 2>&1 || print_warn "Could not restart the DNS Router"
        print_ok "Updated dnstm from ${before} to ${after}"
    else
        print_ok "dnstm ${after} is up to date"
    fi
}

# ─── Service Settings ──────────────────────────────────────────────────────────

# microsocks_is_ours - dnstm before 0.8 installed it with this description.
# Another one belongs to the administrator.
microsocks_is_ours() { grep -qsx 'Description=Microsocks SOCKS5 Proxy' "${UNIT_DIR}/microsocks.service"; }

# service_units - all units of dnstm on this server
service_units() {
    local f
    for f in "$UNIT_DIR"/dnstm-*.service "$UNIT_DIR"/microsocks.service; do
        [[ -f "$f" ]] || continue
        [[ "$f" != */microsocks.service ]] || microsocks_is_ours || continue
        basename "$f"
    done
}

# restart_checked <unit>... - restarts units that run now. Prints the units
# that do not stay up.
restart_checked() {
    local unit running=() bad=()
    for unit in "$@"; do unit_active "$unit" && running+=("$unit"); done
    ((${#running[@]} > 0)) || return 0
    systemctl reset-failed "${running[@]}" 2>/dev/null
    systemctl restart "${running[@]}" 2>/dev/null
    # A unit that cannot start is waiting for its next attempt (5 seconds) by now
    sleep 3
    for unit in "${running[@]}"; do unit_active "$unit" || bad+=("$unit"); done
    ((${#bad[@]} == 0)) && return 0
    printf '%s\n' "${bad[@]}"
    return 1
}

# Limits on top of the hardening that dnstm puts in its units. AF_NETLINK is
# needed by the SOCKS proxy, which reads this server's addresses with it.
hardening_text() {
    local mem="512M"
    [[ "$1" == dnstm-dnsrouter.service || "$1" == dnstm-socks.service ]] && mem="1G"
    cat <<EOF
# Written by dnstm-setup
[Service]
PrivateDevices=yes
ProtectKernelLogs=yes
ProtectClock=yes
ProtectHostname=yes
LockPersonality=yes
RestrictNamespaces=yes
SystemCallArchitectures=native
RestrictAddressFamilies=AF_UNIX AF_INET AF_INET6 AF_NETLINK
UMask=0077
LogRateLimitIntervalSec=30s
LogRateLimitBurst=100
MemoryMax=${mem}
EOF
}

# harden_services - writes the settings and restarts only units that change.
# Units that do not stay up with them go back to how dnstm made them.
harden_services() {
    local unit changed=() bad
    for unit in $(service_units); do
        hardening_text "$unit" | write_if_changed "${UNIT_DIR}/${unit}.d/20-hardening.conf" 644
        case $? in
            0) changed+=("$unit") ;;
            2) print_warn "Could not write the settings of ${unit}" ;;
        esac
    done
    ((${#changed[@]} > 0)) || return 0
    systemctl daemon-reload
    bad=$(restart_checked "${changed[@]}") && {
        print_ok "Hardened ${#changed[@]} service(s)"
        return 0
    }
    for unit in $bad; do
        print_warn "${unit} does not run with the extra hardening; removed it for this unit"
        rm -f "${UNIT_DIR:?}/${unit:?}.d/20-hardening.conf"
    done
    systemctl daemon-reload
    # shellcheck disable=SC2086
    systemctl reset-failed $bad 2>/dev/null
    # shellcheck disable=SC2086
    systemctl restart $bad 2>/dev/null
    return 1
}

# limit_logs - keeps tunnel messages from filling the disk
limit_logs() {
    local used
    if [[ -d /etc/rsyslog.d ]]; then
        if write_if_changed "$RSYSLOG_FILTER" 644 <<'EOF'; then
:programname, isequal, "dnstt-server" stop
:programname, isequal, "noizdns-server" stop
:programname, isequal, "vaydns-server" stop
:programname, isequal, "slipstream-server" stop
:programname, isequal, "dnstm" stop
EOF
            systemctl try-restart rsyslog 2>/dev/null
            print_ok "Tunnel messages no longer go to /var/log/syslog"
        fi
    fi
    if [[ ! -f "$JOURNALD_DROPIN" ]]; then
        # Keep a limit that was set by hand, and never delete old messages of
        # other programs without being asked (--cleanup does)
        grep -qsE '^[[:space:]]*SystemMaxUse=' /etc/systemd/journald.conf /etc/systemd/journald.conf.d/*.conf && return 0
        used=$(du -sm /var/log/journal 2>/dev/null | cut -f1)
        if ((${used:-0} > 200)); then
            print_info "The system journal uses ${used} MB. Shrink and limit it with: ${SELF_CMD} --cleanup"
            return 0
        fi
    fi
    if write_if_changed "$JOURNALD_DROPIN" 644 <<'EOF'; then
[Journal]
SystemMaxUse=200M
RuntimeMaxUse=100M
EOF
        systemctl restart systemd-journald 2>/dev/null
        print_ok "Limited the system journal to 200 MB"
    fi
    return 0
}

# ─── NoizDNS ───────────────────────────────────────────────────────────────────
#
# dnstm runs NoizDNS tunnels as DNSTT tunnels. A drop-in replaces the program
# and gives it the same port, key, MTU and upstream through the environment.

# read_dnstt_unit <tag> - sets U_PORT, U_KEY, U_MTU, U_DOMAIN and U_UPSTREAM
# from the unit dnstm wrote. dnstm 0.8 and later quotes every argument.
read_dnstt_unit() {
    local line words=() i
    U_LISTEN="" U_PORT="" U_KEY="" U_MTU="" U_DOMAIN="" U_UPSTREAM=""
    line=$(grep -m1 '^ExecStart=' "${UNIT_DIR}/dnstm-$1.service" 2>/dev/null) || return 1
    line="${line#ExecStart=}"
    read -ra words <<<"${line//\"/}"
    for ((i = 1; i < ${#words[@]}; i++)); do
        case "${words[i]}" in
            -udp)
                # Behind the DNS Router only this server connects. In
                # single-tunnel mode dnstm gives the public address here.
                U_LISTEN="${words[++i]}"
                [[ "$U_LISTEN" != :* ]] || U_LISTEN="127.0.0.1${U_LISTEN}"
                U_PORT="${U_LISTEN##*:}"
                ;;
            -privkey-file) U_KEY="${words[++i]}" ;;
            -mtu) U_MTU="${words[++i]}" ;;
            -*) return 1 ;;
            *) if [[ -z "$U_DOMAIN" ]]; then U_DOMAIN="${words[i]}"; else U_UPSTREAM="${words[i]}"; fi ;;
        esac
    done
    [[ "$U_PORT" =~ ^[0-9]+$ && -n "$U_KEY" && -n "$U_DOMAIN" && -n "$U_UPSTREAM" ]]
}

noiz_dropin_text() {
    read_dnstt_unit "$1" || return 1
    cat <<EOF
# Written by dnstm-setup: runs this tunnel with the NoizDNS server
[Service]
ExecStart=
ExecStart=${NOIZDNS_BIN} -privkey-file ${U_KEY}${U_MTU:+ -mtu ${U_MTU}} ${U_DOMAIN}
Environment=TOR_PT_MANAGED_TRANSPORT_VER=1
Environment=TOR_PT_SERVER_TRANSPORTS=dnstt
Environment=TOR_PT_SERVER_BINDADDR=dnstt-${U_LISTEN}
Environment=TOR_PT_ORPORT=${U_UPSTREAM}
EOF
}

# write_noiz_dropin <tag> - returns like write_if_changed
write_noiz_dropin() {
    local text
    text=$(noiz_dropin_text "$1") || return 2
    write_if_changed "$(dropin_dir "$1")/10-noizdns-binary.conf" 644 <<<"$text"
}

# refresh_noiz_tunnels - after anything that can change port, MTU or upstream
refresh_noiz_tunnels() {
    local tag changed=() bad failed=false
    load_tunnels || return 1
    for tag in "${TAGS[@]}"; do
        [[ "${T_KIND[$tag]}" == noiz ]] || continue
        ensure_noizdns_binary || return 1
        write_noiz_dropin "$tag"
        case $? in
            0) changed+=("dnstm-${tag}.service") ;;
            2)
                print_warn "Could not set up the NoizDNS server for ${tag}"
                failed=true
                ;;
        esac
    done
    if ((${#changed[@]} > 0)); then
        systemctl daemon-reload
        if bad=$(restart_checked "${changed[@]}"); then
            print_ok "Updated ${#changed[@]} NoizDNS tunnel(s)"
        else
            print_warn "Not running: $(paste -sd' ' <<<"$bad"). Check: ${SELF_CMD} --diag"
            failed=true
        fi
    fi
    [[ "$failed" == false ]]
}

# ─── MTU ───────────────────────────────────────────────────────────────────────

tunnel_mtu() {
    local f line mtu=""
    for f in "${UNIT_DIR}/dnstm-$1.service" "$(dropin_dir "$1")"/*.conf; do
        [[ -f "$f" ]] || continue
        # The last one counts, as it does for systemd
        line=$(grep -E '^ExecStart=.+' "$f") || continue
        [[ "${line//\"/}" =~ -mtu[[:space:]]+([0-9]+) ]] && mtu="${BASH_REMATCH[1]}"
    done
    printf '%s' "${mtu:-1232}"
}

# set_tunnel_mtu <mtu> <tag>... - keys stay the same
set_tunnel_mtu() {
    local mtu="$1" work out tag f rc=0 legacy=()
    shift
    if ! dnstm_is_current; then
        print_fail "This needs dnstm ${DNSTM_MIN} or later. Update it first with: ${SELF_CMD} --update"
        return 1
    fi
    ensure_tool jq jq || return 1
    work=$(mktemp -d) || return 1
    if ! DN_TIMEOUT=30 dn config export -o "${work}/old.json" >/dev/null 2>&1 || ! jq --argjson mtu "$mtu" '
            .tunnels |= map(if IN(.tag; $ARGS.positional[])
                then (if .transport == "vaydns" then .vaydns.mtu = $mtu
                      elif .transport == "dnstt" then .dnstt.mtu = $mtu else . end)
                else . end)' "${work}/old.json" --args "$@" >"${work}/new.json"; then
        rm -rf "${work:?}"
        print_fail "Could not read the dnstm configuration"
        return 1
    fi
    out=$(DN_TIMEOUT=300 dn config load "${work}/new.json" 2>&1) || rc=$?
    rm -rf "${work:?}"
    if ((rc != 0)); then
        print_fail "dnstm did not accept the change:"
        show_tail "$out"
        return 1
    fi
    for tag in "$@"; do
        # An override of an earlier version of this script would win
        if [[ -f "$(dropin_dir "$tag")/mtu-override.conf" ]]; then
            rm -f "${UNIT_DIR:?}/dnstm-${tag:?}.service.d/mtu-override.conf"
            legacy+=("dnstm-${tag}.service")
        fi
        for f in "$(dropin_dir "$tag")"/10-{xray-upstream,vaydns-binary}.conf; do
            [[ -f "$f" ]] || continue
            sed -i -E "/^ExecStart=.+/s/-mtu +[0-9]+/-mtu ${mtu}/" "$f"
            legacy+=("dnstm-${tag}.service")
        done
    done
    systemctl daemon-reload
    ((${#legacy[@]} > 0)) && systemctl restart "${legacy[@]}" 2>/dev/null
    refresh_noiz_tunnels
}

do_change_mtu() {
    local tag tags=() input mtu
    banner
    require_root --manage
    require_dnstm
    print_header "Change Tunnel MTU"
    load_tunnels_or_explain || return 1
    for tag in "${TAGS[@]}"; do
        [[ "${T_KIND[$tag]}" == slip ]] && continue
        tags+=("$tag")
        printf '  %s%-18s%s MTU %s%s%s\n' "$BOLD" "$tag" "$NC" "$GREEN" "$(tunnel_mtu "$tag")" "$NC"
    done
    if ((${#tags[@]} == 0)); then
        print_warn "There are no DNSTT, NoizDNS or VayDNS tunnels. MTU does not apply to Slipstream."
        return 0
    fi
    printf '\n'
    print_dim "If tunnels connect but no data arrives, a resolver on the way drops large"
    print_dim "answers. Try 1100, then 900, 700, 512. Higher is faster when it works."
    printf '\n'
    while true; do
        ask input "New MTU for these tunnels (512-1400, 0 to cancel)" "1100"
        [[ "$input" == 0 ]] && {
            print_info "Nothing changed."
            return 0
        }
        mtu=$(parse_mtu "$input") && break
        print_fail "Enter a number from 512 to 1400."
    done
    print_info "Restarting the tunnels with MTU ${mtu}..."
    set_tunnel_mtu "$mtu" "${tags[@]}" || return 1
    for tag in "${tags[@]}"; do
        if [[ "$(tunnel_mtu "$tag")" == "$mtu" ]]; then
            print_ok "${tag}: MTU ${mtu}"
        else
            print_fail "${tag}: MTU is still $(tunnel_mtu "$tag")"
        fi
    done
    print_info "Keys and share links stay the same."
}

# ─── SSH Server ────────────────────────────────────────────────────────────────

sshd_port() {
    local p
    p=$(sshd -T 2>/dev/null | awk '$1 == "port" {print $2; exit}')
    printf '%s' "${p:-22}"
}

ssh_reload() {
    systemctl reload ssh 2>/dev/null || systemctl reload sshd 2>/dev/null ||
        systemctl restart ssh 2>/dev/null || systemctl restart sshd 2>/dev/null
}

# sshd_answers <port>
sshd_answers() {
    [[ "$(timeout 5 bash -c "exec 3<>/dev/tcp/127.0.0.1/$1; head -c 4 <&3" 2>/dev/null)" == "SSH-" ]]
}

# admin_ip - address of the person running this script over SSH. sudo removes
# SSH_CONNECTION, but the shell that started sudo still has it.
admin_ip() {
    local pid=$$ ip=""
    while [[ "$pid" =~ ^[0-9]+$ ]] && ((pid > 1)); do
        ip=$(tr '\0' '\n' 2>/dev/null <"/proc/${pid}/environ" | sed -n 's/^SSH_CONNECTION=\([^ ]*\) .*/\1/p')
        [[ -z "$ip" ]] || break
        pid=$(awk '$1 == "PPid:" {print $2}' "/proc/${pid}/status" 2>/dev/null)
    done
    [[ -n "$ip" ]] || ip=$(who -m 2>/dev/null | sed -n 's/.*(\([0-9a-fA-F.:]*\))$/\1/p')
    ip="${ip#::ffff:}"
    is_ipv4 "$ip" || [[ "$ip" =~ ^[0-9a-fA-F]*:[0-9a-fA-F:]+$ ]] || return 1
    printf '%s' "$ip"
}

# relax_ssh_limits - sshtun-user allows 3 login attempts and only the newest
# MACs for everyone. That locks out administrators whose SSH agent offers
# several keys, and older tunnel clients. The first value sshd reads counts, so
# this file must sort before 99-tunnel-base.conf.
relax_ssh_limits() {
    [[ -f /etc/ssh/sshd_config.d/99-tunnel-base.conf ]] || return 0
    write_if_changed "$SSHD_COMPAT" 644 <<'EOF'
# Written by dnstm-setup
MaxAuthTries 6
LoginGraceTime 60
MACs hmac-sha2-256-etm@openssh.com,hmac-sha2-512-etm@openssh.com,hmac-sha2-256,hmac-sha2-512
EOF
    (($? == 0)) || return 0
    if ! sshd -t 2>/dev/null; then
        rm -f "${SSHD_COMPAT:?}"
        print_warn "sshd does not accept the compatibility settings; left them out"
        return 1
    fi
    ssh_reload
}

# never_banned - the addresses fail2ban ignores now
never_banned() {
    local jail out
    for jail in sshtunnel sshd; do
        out=$(fail2ban-client get "$jail" ignoreip 2>/dev/null) || continue
        sed -n 's/^[|`]- *//p' <<<"$out"
        return 0
    done
}

# spare_admin_from_bans - fail2ban must not lock out the person who sets up the
# server. This file is read last, so it repeats the addresses already set.
spare_admin_from_bans() {
    local ip known i
    have fail2ban-client || return 0
    # It can have been installed a moment ago
    for ((i = 0; i < 5; i++)); do fail2ban-client ping >/dev/null 2>&1 && break || sleep 1; done
    if ! ip=$(admin_ip); then
        print_warn "Your own address is not known, so fail2ban can ban you after wrong passwords."
        print_info "Undo a ban from the console of your provider: fail2ban-client unban --all"
        return 0
    fi
    known=$(never_banned | paste -sd' ')
    [[ -n "$known" ]] || known="127.0.0.1/8 ::1"
    if [[ " $known " != *" $ip "* ]]; then
        printf '# Written by dnstm-setup: addresses that are never banned\n[DEFAULT]\nignoreip = %s\n' "$known $ip" |
            write_if_changed "$FAIL2BAN_LOCAL" 644
        fail2ban-client reload >/dev/null 2>&1 || systemctl restart fail2ban 2>/dev/null
        print_ok "fail2ban will not ban your address (${ip})"
    fi
}

# stun <arguments> - runs sshtun-user without a terminal. Older versions reach for
# the terminal and then stop for good, because they run in the background.
stun() { TERM=dumb setsid -w timeout --kill-after=5 "${ST_TIMEOUT:-30}" sshtun-user "$@" </dev/null; }

fetch_sshtun_user() {
    local arch
    arch=$(detect_architecture) || return 1
    print_info "Downloading sshtun-user..."
    fetch_binary "${BIN_DIR}/sshtun-user" "https://github.com/net2share/sshtun-user/releases/latest/download/sshtun-user-linux-${arch}" || {
        print_fail "Could not download sshtun-user. Check the network and try again."
        return 1
    }
    hash -r
}

# ensure_sshtun_user - versions that need a terminal for every command are replaced
ensure_sshtun_user() {
    if have sshtun-user && runs_here "${BIN_DIR}/sshtun-user" && stun list >/dev/null 2>&1; then return 0; fi
    fetch_sshtun_user
}

# prepare_ssh_tunnels - installs sshtun-user and its sshd settings
prepare_ssh_tunnels() {
    local out rc=0 err
    if ! have sshd; then
        print_fail "This server has no SSH server (sshd). SSH tunnels need one."
        return 1
    fi
    mkdir -p /run/sshd
    if ! err=$(sshd -t 2>&1); then
        print_fail "The SSH server configuration already has an error. Fix it first:"
        show_tail "$err"
        return 1
    fi
    ensure_sshtun_user || return 1
    if [[ ! -f /etc/ssh/sshd_config.d/99-tunnel-base.conf ]]; then
        print_info "Setting up the SSH server for tunnel users (can take a minute)..."
        out=$(ST_TIMEOUT=600 stun configure 2>&1) || rc=$?
        if ((rc != 0)); then
            print_fail "sshtun-user could not set up the SSH server:"
            show_tail "$out" 10
            return 1
        fi
    fi
    relax_ssh_limits
    if ! err=$(sshd -t 2>&1); then
        print_fail "The SSH server configuration has an error after the change:"
        show_tail "$err"
        print_warn "Do not close this session before it is fixed (files: /etc/ssh/sshd_config.d/)"
        return 1
    fi
    spare_admin_from_bans
    print_ok "SSH server is ready for tunnel users"
}

# ssh_tunnel_users - prints "name<tab>mode" lines, from the groups that
# sshtun-user puts its users in
ssh_tunnel_users() {
    local group mode gid members
    for mode in password key; do
        group=$(getent group "sshtunnel-${mode}") || continue
        IFS=: read -r _ _ gid members <<<"$group"
        getent passwd | awk -F: -v gid="$gid" -v members=",${members}," -v mode="$mode" \
            '$4 == gid || index(members, "," $1 ",") {print $1 "\t" mode}'
    done
}

is_tunnel_user() { [[ $'\n'"$(ssh_tunnel_users | cut -f1)"$'\n' == *$'\n'"$1"$'\n'* ]]; }

valid_ssh_user() { [[ "$1" =~ ^[a-z_][a-z0-9_-]{0,30}$ ]]; }

valid_ssh_pass() {
    local LC_ALL=C
    [[ ${#1} -ge 6 && ${#1} -le 256 && "$1" != *[!\ -~]* && "$1" != *"|"* && "$1" != -* ]]
}

# ask_ssh_password <variable>
ask_ssh_password() {
    local __pw
    while true; do
        ask __pw "Enter password for SSH tunnel user (leave blank to generate one)"
        if [[ -z "$__pw" ]]; then
            __pw=$(random_text 16)
            print_ok "Generated password: ${GREEN}${__pw}${NC}"
        fi
        valid_ssh_pass "$__pw" && break
        print_fail "Use 6-256 printable characters, no |, and no dash at the start."
    done
    printf -v "$1" '%s' "$__pw"
}

# ssh_name_is_free <name> - false for accounts that are not tunnel users
ssh_name_is_free() {
    if id "$1" >/dev/null 2>&1 && ! is_tunnel_user "$1"; then
        print_fail "'$1' already is a normal account on this server. Choose another name."
        return 1
    fi
}

# save_ssh_user <name> <password> - creates the user or changes the password
save_ssh_user() {
    local out rc=0 action="create" word="created" port
    ssh_name_is_free "$1" || return 1
    if is_tunnel_user "$1"; then action="update" word="updated"; fi
    out=$(ST_TIMEOUT=300 stun "$action" "$1" --insecure-password "$(random_text 24)" 2>&1) || rc=$?
    # The command line of a program is visible to every local user, so the real
    # password goes another way
    if ((rc == 0)); then out=$(printf '%s:%s\n' "$1" "$2" | chpasswd 2>&1) || rc=$?; fi
    if ((rc != 0)) || ! is_tunnel_user "$1"; then
        print_fail "Could not ${action} the SSH tunnel user '$1':"
        show_tail "$out"
        return 1
    fi
    SSH_USER="$1" SSH_PASS="$2"
    save_ssh_credentials "$1" "$2"
    print_ok "SSH tunnel user '$1' ${word}"
    if grep -qE '^allow(users|groups) ' <<<"$(sshd -T 2>/dev/null)"; then
        print_warn "Your SSH server only accepts certain users (AllowUsers/AllowGroups)."
        print_warn "Add '$1' there, or the SSH tunnels cannot log in."
    fi
    port=$(sshd_port)
    sshd_answers "$port" || print_warn "The SSH server does not answer on 127.0.0.1:${port}. SSH tunnels need it."
    return 0
}

# ─── Creating Tunnels ──────────────────────────────────────────────────────────

# The tunnels of one domain: kind, backend, subdomain, name of the first tunnel
TUNNEL_SET=(
    "slip socks t slip"
    "dnstt socks d dnstt"
    "noiz socks n noiz"
    "vay socks v vay"
    "slip ssh s slip-ssh"
    "dnstt ssh ds dnstt-ssh"
    "noiz ssh z noiz-ssh"
    "vay ssh vz vay-ssh"
)

# set_tag <base name> <number> - slip1, slip2 ... and slip-ssh, slip-ssh2 ...
set_tag() {
    if [[ "$1" == *-ssh && "$2" == 1 ]]; then printf '%s' "$1"; else printf '%s%s' "$1" "$2"; fi
}

# create_tunnel <kind> <backend> <domain> <tag> [mtu] - adds the tunnel to dnstm.
# Call finish_tunnels when all are added.
create_tunnel() {
    local kind="$1" backend="$2" domain="$3" tag="$4" mtu="${5:-$DNSTT_MTU}" out rc=0 args
    args=(--backend "$backend" --domain "$domain" --tag "$tag")
    case "$kind" in
        slip) args+=(--transport slipstream) ;;
        vay) args+=(--transport vaydns --dnstt-compat --mtu "$mtu") ;; # SlipNet uses its DNSTT client
        *) args+=(--transport dnstt --mtu "$mtu") ;;
    esac
    if [[ "$kind" == noiz ]] && ! ensure_noizdns_binary; then
        print_fail "Skipped ${tag} (${domain}): the NoizDNS server is missing"
        return 1
    fi
    # Settings left by a removed tunnel would change a new one with its name
    if [[ ! -f "${UNIT_DIR}/dnstm-${tag}.service" ]]; then
        rm -rf "${UNIT_DIR:?}/dnstm-${tag:?}.service.d"
    fi
    out=$(DN_TIMEOUT=180 dn tunnel add "${args[@]}" 2>&1) || rc=$?
    if ((rc != 0)); then
        print_fail "Could not create ${tag} (${domain}):"
        show_tail "$out"
        return 1
    fi
    if [[ "$kind" == noiz ]]; then
        write_noiz_dropin "$tag"
        if (($? == 2)); then
            print_fail "Could not set up the NoizDNS server for ${tag}; removed the tunnel again"
            delete_tunnel "$tag" >/dev/null
            return 1
        fi
    fi
    if [[ "$kind" == xray ]]; then backend="port ${backend#xray-}"; else backend="${backend^^}"; fi
    print_ok "Created ${tag} ($(kind_name "$kind") + ${backend}, ${domain})"
}

# finish_tunnels - service settings for new tunnels, then a fresh tunnel list
finish_tunnels() {
    local tag units=()
    load_tunnels || return 1
    for tag in "${TAGS[@]}"; do
        # A new NoizDNS tunnel still runs the DNSTT server until its restart
        [[ "${T_KIND[$tag]}" == noiz && ! -f "$(dropin_dir "$tag")/20-hardening.conf" ]] && units+=("dnstm-${tag}.service")
    done
    if ! harden_services && ((${#units[@]} > 0)); then
        systemctl daemon-reload
        systemctl restart "${units[@]}" 2>/dev/null
    fi
    load_tunnels
}

# delete_tunnel <tag> - removes the tunnel, its settings and its Xray backend
delete_tunnel() {
    local tag="$1" backend="${T_BACKEND[$1]:-}" out rc=0 other
    out=$(dn tunnel remove -t "$tag" --force 2>&1) || rc=$?
    if ((rc != 0)); then
        print_fail "Could not remove ${tag}:"
        show_tail "$out"
        return 1
    fi
    rm -rf "${UNIT_DIR:?}/dnstm-${tag:?}.service.d"
    systemctl daemon-reload
    rm -f "${XRAY_CONF_DIR:?}/${tag:?}.conf"
    if [[ "$backend" == xray-* ]]; then
        for other in "${TAGS[@]}"; do
            [[ "$other" != "$tag" && "${T_BACKEND[$other]}" == "$backend" ]] && backend=""
        done
        [[ -n "$backend" ]] && dn backend remove -t "$backend" --force >/dev/null 2>&1
    fi
    print_ok "Removed tunnel: ${tag}"
}

# create_tunnel_set - makes the tunnels of DOMAIN that do not exist yet. Sets
# SET_TAGS (all tunnels of the domain now) and SET_FAILED (how many failed).
SET_TAGS=() SET_FAILED=0
create_tunnel_set() {
    local spec kind backend sub base tag n number=0 free
    SET_TAGS=() SET_FAILED=0
    load_tunnels_or_explain || return 1

    # Use the number this domain already has, or the first one that is free
    for spec in "${TUNNEL_SET[@]}"; do
        read -r kind backend sub base <<<"$spec"
        tag=$(tag_for_domain "${sub}.${DOMAIN}") || continue
        for ((n = 1; n < 100; n++)); do
            [[ "$tag" == "$(set_tag "$base" "$n")" ]] && number=$n && break 2
        done
    done
    if ((number == 0)); then
        for ((number = 1; number < 1000; number++)); do
            free=true
            for spec in "${TUNNEL_SET[@]}"; do
                read -r kind backend sub base <<<"$spec"
                tag_exists "$(set_tag "$base" "$number")" && free=false
            done
            [[ "$free" == true ]] && break
        done
    fi

    for spec in "${TUNNEL_SET[@]}"; do
        read -r kind backend sub base <<<"$spec"
        if tag=$(tag_for_domain "${sub}.${DOMAIN}"); then
            print_ok "${sub}.${DOMAIN} already has a tunnel (${tag}); keeping it and its keys"
            SET_TAGS+=("$tag")
            continue
        fi
        n=$number
        while tag_exists "$(set_tag "$base" "$n")"; do n=$((n + 1)); done
        tag=$(set_tag "$base" "$n")
        if create_tunnel "$kind" "$backend" "${sub}.${DOMAIN}" "$tag"; then
            SET_TAGS+=("$tag")
        else
            SET_FAILED=$((SET_FAILED + 1))
        fi
    done
    ((${#SET_TAGS[@]} > 0))
}

# report_tunnels <tag>... - prints which tunnels run. Returns 1 if one does not.
report_tunnels() {
    local tag bad=0
    for tag in "$@"; do
        if [[ "${T_STATUS[$tag]:-}" == Running* ]] && unit_active "dnstm-${tag}.service"; then
            continue
        fi
        print_fail "${tag} is not running. See: journalctl -u dnstm-${tag} -n 30"
        bad=$((bad + 1))
    done
    if ((bad == 0)); then
        if (($# == 1)); then print_ok "$1 is running"; else print_ok "All $# tunnels are running"; fi
    fi
    return $((bad > 0))
}

# ─── DNS Records ───────────────────────────────────────────────────────────────

dig_names() { dig +short +time=4 +tries=2 "$@" 2>/dev/null | grep -E '^[A-Za-z0-9._-]+\.$' | tr 'A-Z' 'a-z'; }
dig_ipv4() { dig +short +time=4 +tries=2 "$@" 2>/dev/null | grep -E '^[0-9.]+$'; }

# check_dns_records <tunnel domain>... - checks what the servers of the parent
# zone say, because the tunnel servers do not answer normal questions about
# their own names. Returns 0 if all are right, 1 if not, 2 if unknown.
check_dns_records() {
    local domain zone server="" servers="" zone_of="" target answer ip bad=0 good=0 unknown=0
    for domain in "$@"; do
        zone="${domain#*.}"
        if [[ "$zone" != "$zone_of" ]]; then
            zone_of="$zone" servers=""
            while [[ "$zone" == *.* ]]; do
                servers=$(dig_names NS "$zone" @1.1.1.1 | head -n 4)
                [[ -n "$servers" ]] || servers=$(dig_names NS "$zone" @8.8.8.8 | head -n 4)
                [[ -n "$servers" ]] && break
                zone="${zone#*.}"
            done
        fi
        # The first server that answers counts, also for the domains after this one
        answer=""
        for server in $servers; do
            answer=$(dig +norecurse +time=3 +tries=1 NS "$domain" "@${server}" 2>/dev/null)
            if [[ "$answer" == *"status: NOERROR"* || "$answer" == *"status: NXDOMAIN"* ]]; then
                servers="$server"
                break
            fi
            answer=""
        done
        if [[ -z "$answer" ]]; then
            unknown=$((unknown + 1))
            continue
        fi
        target=$(awk -v d="${domain}." 'tolower($1) == d && $4 == "NS" {print tolower($5); exit}' <<<"$answer")
        if [[ -z "$target" ]]; then
            print_warn "${domain}: the NS record is missing (should point to ns.${domain#*.})"
            bad=$((bad + 1))
            continue
        fi
        ip=$(dig_ipv4 A "$target" "@${server}" | head -n 1)
        [[ -n "$ip" ]] || ip=$(dig_ipv4 A "$target" @1.1.1.1 | head -n 1)
        if [[ -z "$ip" ]]; then
            print_warn "${domain}: it points to ${target%.}, which has no A record"
            bad=$((bad + 1))
        elif [[ -n "$SERVER_IP" && "$ip" != "$SERVER_IP" ]]; then
            print_warn "${domain}: ${target%.} is ${ip}, but this server is ${SERVER_IP} (wrong address, or proxy is on)"
            bad=$((bad + 1))
        else
            good=$((good + 1))
        fi
    done
    ((bad == 0)) || return 1
    ((unknown == 0 && good > 0)) || return 2
}

# internet_reaches_us <tunnel domain> - lets a public resolver ask this server.
# Not for Slipstream, which answers such questions with an error.
internet_reaches_us() {
    local out resolver
    for resolver in 8.8.8.8 1.1.1.1; do
        out=$(dig +time=6 +tries=1 TXT "$(random_text 8).$1" "@${resolver}" 2>/dev/null)
        [[ "$out" == *"status: NXDOMAIN"* || "$out" == *"status: NOERROR"* ]] && return 0
    done
    return 1
}

# router_answers <tunnel domain> - asks the DNS Router on this server. It can
# listen on one address only.
router_answers() {
    local addr
    addr=$(ss -H -ulnp 'sport = :53' 2>/dev/null | awk '/"dnstm"/ {print $4; exit}')
    addr="${addr%:53}"
    addr="${addr%%%*}"
    addr="${addr//[\[\]]/}"
    case "$addr" in "" | "*" | 0.0.0.0 | ::) addr="127.0.0.1" ;; esac
    [[ "$(dig +time=3 +tries=2 TXT "$(random_text 8).$1" "@${addr}" 2>/dev/null)" == *"status: "* ]]
}

print_manual_records() {
    local spec kind backend sub base n=1 lines
    lines=("Record 1:  Type: A   | Name: ns  | Value: ${SERVER_IP}" "           Proxy: OFF (DNS Only - grey cloud)" "")
    for spec in "${TUNNEL_SET[@]}"; do
        read -r kind backend sub base <<<"$spec"
        n=$((n + 1))
        lines+=("$(printf 'Record %d:  Type: NS  | Name: %-3s | Value: ns.%s' "$n" "$sub" "$DOMAIN")")
    done
    print_info "Create these DNS records for ${DOMAIN}:"
    printf '\n'
    print_box "${lines[@]}"
    printf '\n'
    if [[ "$DOMAIN" == *.*.* ]]; then
        print_warn "The names are relative to ${DOMAIN}. If your DNS provider manages a domain above it,"
        print_warn "add the rest to each name: the first record is ns.${DOMAIN}"
        printf '\n'
    fi
    print_warn "The A record MUST be DNS Only (grey cloud, NOT orange)"
    print_warn "The A record name must be \"ns\" (not \"tns\")"
    printf '\n  Subdomain purposes:\n'
    for spec in "${TUNNEL_SET[@]}"; do
        read -r kind backend sub base <<<"$spec"
        printf '    %-3s = %s + %s tunnel\n' "$sub" "$(kind_name "$kind")" "${backend^^}"
    done
}

# ─── Cloudflare ────────────────────────────────────────────────────────────────

CF_TOKEN="" CF_BODY="" CF_ZONE=""

# cf_call <method> <path> [json] - answer in CF_BODY. The token goes through
# standard input, so that it does not show up in the process list.
cf_call() {
    local args=(-sS --max-time 25 -X "$1" -H "Content-Type: application/json" -K -)
    [[ -n "${3:-}" ]] && args+=(--data "$3")
    CF_BODY=$(curl "${args[@]}" "${CF_API}$2" 2>/dev/null <<<"header = \"Authorization: Bearer ${CF_TOKEN}\"")
    [[ "$(jq -r '.success' 2>/dev/null <<<"$CF_BODY")" == true ]]
}

cf_error() {
    local msg
    msg=$(jq -r '[.errors[]? | .message, (.error_chain[]?.message)] | map(select(. != null)) | join("; ")' 2>/dev/null <<<"$CF_BODY")
    printf '%s' "${msg:-no usable answer from Cloudflare}"
}

# cf_find_zone <domain> - sets CF_ZONE. The domain can be a subdomain of a zone.
cf_find_zone() {
    local name="$1"
    CF_ZONE=""
    while [[ "$name" == *.* ]]; do
        if ! cf_call GET "/zones?name=${name}"; then
            print_fail "Cloudflare: $(cf_error)"
            print_info "Check the token at https://dash.cloudflare.com/profile/api-tokens"
            return 1
        fi
        CF_ZONE=$(jq -r '.result[0].id // empty' <<<"$CF_BODY")
        if [[ -n "$CF_ZONE" ]]; then
            print_ok "Found ${name} in your Cloudflare account"
            return 0
        fi
        name="${name#*.}"
    done
    print_fail "This token has no access to ${1}"
    print_info "Add the domain to Cloudflare, and allow the token to edit its zone"
    return 1
}

# cf_set_record <type> <name> <content> - 0 if the record is right afterwards
cf_set_record() {
    local type="$1" name="$2" content="$3" payload count id old proxied
    if ! cf_call GET "/zones/${CF_ZONE}/dns_records?name=${name}&type=${type}&per_page=100"; then
        print_fail "${type} ${name}: $(cf_error)"
        return 1
    fi
    payload=$(jq -nc --arg t "$type" --arg n "$name" --arg c "$content" \
        '{type: $t, name: $n, content: $c, ttl: 3600} + (if $t == "A" then {proxied: false} else {} end)')
    count=$(jq '.result | length' <<<"$CF_BODY")
    if ((count == 0)); then
        if cf_call POST "/zones/${CF_ZONE}/dns_records" "$payload"; then
            print_ok "Created ${type} ${name} → ${content}"
            return 0
        fi
        print_fail "${type} ${name}: $(cf_error)"
        return 1
    fi
    if ((count > 1)); then
        print_fail "${type} ${name} has ${count} records: $(jq -r '[.result[].content] | join(", ")' <<<"$CF_BODY")"
        print_info "Delete all but the one with ${content} in the Cloudflare dashboard"
        return 1
    fi
    IFS=$'\t' read -r id old proxied < <(jq -r '.result[0] | [.id, .content, (.proxied // false)] | @tsv' <<<"$CF_BODY")
    old="${old%.}"
    if [[ "${old,,}" == "$content" && "$proxied" != true ]]; then
        print_ok "${type} ${name} is already right"
        return 0
    fi
    if [[ "${old,,}" == "$content" ]]; then
        print_warn "${type} ${name} has the Cloudflare proxy on (orange cloud); tunnels cannot work with it"
    else
        print_warn "${type} ${name} now points to ${old}, but has to point to ${content}"
    fi
    if ! confirm "Change this record?" "y"; then
        return 1
    fi
    if cf_call PATCH "/zones/${CF_ZONE}/dns_records/${id}" "$payload"; then
        print_ok "Changed ${type} ${name} → ${content}"
        return 0
    fi
    print_fail "${type} ${name}: $(cf_error)"
    return 1
}

cloudflare_records() {
    local spec kind backend sub base failed=0
    ensure_tool jq jq || return 1
    cat <<EOF

  ${BOLD}How to get a Cloudflare API Token:${NC}

  ${BOLD}1.${NC} Go to: ${GREEN}https://dash.cloudflare.com/profile/api-tokens${NC}
  ${BOLD}2.${NC} Click ${BOLD}Create Token${NC}
  ${BOLD}3.${NC} Select the ${BOLD}Edit zone DNS${NC} template
  ${BOLD}4.${NC} Under ${BOLD}Zone Resources${NC}, select your domain (or All Zones)
  ${BOLD}5.${NC} Click ${BOLD}Continue to summary${NC} → ${BOLD}Create Token${NC}
  ${BOLD}6.${NC} Copy the token (you'll only see it once!)

  ${DIM}The token is used now and is not saved.${NC}

EOF
    while true; do
        ask_hidden CF_TOKEN "Paste your Cloudflare API Token here"
        CF_TOKEN="${CF_TOKEN#Bearer }"
        [[ "$CF_TOKEN" =~ ^[A-Za-z0-9_.-]{20,}$ ]] && break
        print_fail "That does not look like an API token. Please try again."
    done
    cf_find_zone "$DOMAIN" || return 1
    printf '\n'
    cf_set_record A "ns.${DOMAIN}" "$SERVER_IP" || failed=$((failed + 1))
    for spec in "${TUNNEL_SET[@]}"; do
        read -r kind backend sub base <<<"$spec"
        cf_set_record NS "${sub}.${DOMAIN}" "ns.${DOMAIN}" || failed=$((failed + 1))
    done
    CF_TOKEN=""
    printf '\n'
    ((failed == 0)) && return 0
    print_warn "${failed} record(s) are not right yet"
    return 1
}

# setup_dns_records - for DOMAIN. Returns 1 if the user wants to stop.
setup_dns_records() {
    local choice
    printf '  %sHow do you want to set up DNS records?%s\n\n' "$BOLD" "$NC"
    printf '  %s1)%s  Automatic (Cloudflare API)  %s— enter API token, records created for you%s\n' "$BOLD" "$NC" "$DIM" "$NC"
    printf '  %s2)%s  Manual                      %s— create the records yourself%s\n\n' "$BOLD" "$NC" "$DIM" "$NC"
    while true; do
        ask choice "Select (1-2)" "1"
        [[ "$choice" == [12] ]] && break
        print_warn "Please enter 1 or 2."
    done
    if [[ "$choice" == 1 ]]; then
        if cloudflare_records; then
            print_ok "All DNS records are set"
            return 0
        fi
        printf '\n'
        confirm "Create the missing records by hand instead?" "y" || return 1
        printf '\n'
    fi
    print_manual_records
    if ! confirm "Have you created these DNS records?" "n"; then
        printf '\n'
        print_info "Create the DNS records, then run this again."
        return 1
    fi
    return 0
}

# ─── Setup Steps ───────────────────────────────────────────────────────────────

step_preflight() {
    local os_id="" os_name="" free_kb tool
    print_step 1 "Pre-flight Checks"
    require_root
    print_ok "Running as root"
    if [[ ! -d /run/systemd/system ]] || ! have systemctl; then
        print_fail "This system does not run systemd, which the tunnels need"
        exit 1
    fi
    if [[ -f /etc/os-release ]]; then
        os_id=$(. /etc/os-release && printf '%s' "${ID:-}")
        os_name=$(. /etc/os-release && printf '%s' "${PRETTY_NAME:-$ID}")
    fi
    if [[ "$os_id" == ubuntu || "$os_id" == debian ]]; then
        print_ok "OS: ${os_name}"
    else
        print_warn "OS: ${os_name:-unknown} (not Ubuntu/Debian — may work but is not tested)"
    fi
    if ! detect_architecture >/dev/null; then
        print_fail "Processor $(uname -m) is not supported (needs x86, ARM64 or ARMv7)"
        exit 1
    fi
    free_kb=$(df -Pk "$BIN_DIR" 2>/dev/null | awk 'NR == 2 {print $4}')
    if [[ -n "$free_kb" ]] && ((free_kb < 300000)); then
        print_warn "Only $((free_kb / 1024)) MB of disk space is free. ${SELF_CMD} --cleanup can free space used by logs."
    fi
    for tool in "curl curl" "ss iproute2" "jq jq" "dig bind9-dnsutils dnsutils"; do
        # shellcheck disable=SC2086
        ensure_tool $tool || exit 1
    done
    print_ok "Required tools are installed"
    need_server_ip
}

step_free_port53() {
    local users
    print_step 4 "Free Port 53"
    users=$(port53_users)
    if [[ -z "$users" ]]; then
        print_ok "Port 53 is free"
        return 0
    fi
    if [[ "$users" == dnstm ]]; then
        print_ok "Port 53 is used by dnstm (already set up)"
        return 0
    fi
    if [[ " $users " == *" systemd-resolve"* ]]; then
        print_info "systemd-resolved uses port 53 on this server's local address."
        if ! confirm "Turn that off? This server keeps its DNS settings (DNSStubListener=no)" "y"; then
            print_fail "Port 53 must be free for DNS tunnels to work."
            exit 1
        fi
        release_stub_listener || exit 1
        users=$(port53_users)
    fi
    # In single-tunnel mode the active tunnel uses port 53 itself. The next step
    # switches to multi-tunnel mode.
    if [[ "$users" =~ ^(slipstream-serv|dnstt-server|noizdns-server|vaydns-server)$ ]] && have dnstm && single_mode; then
        print_ok "Port 53 is used by a tunnel of dnstm (single-tunnel mode)"
        return 0
    fi
    if [[ -n "$users" && "$users" != dnstm ]]; then
        print_fail "Another program uses port 53: ${users}"
        print_info "Stop it (for example: systemctl disable --now ${users%% *}), then run this again."
        exit 1
    fi
    print_ok "Port 53 is free"
}

step_install_dnstm() {
    local out rc=0
    print_step 5 "Install dnstm"
    if have dnstm; then
        restore_programs || exit 1
        print_ok "dnstm $(dnstm_version) is installed"
        if load_tunnels && ((${#TAGS[@]} > 0)); then
            print_info "It has ${#TAGS[@]} tunnel(s). They stay as they are, with their keys."
        fi
        if ! dnstm_is_current; then
            print_warn "This version is old. The update keeps tunnels, keys and logins."
            if confirm "Update dnstm now? Tunnels stop for a moment" "y"; then
                update_dnstm || exit 1
            fi
        fi
    else
        install_dnstm_binary || exit 1
    fi
    if ! DN_TIMEOUT=20 dn router mode >/dev/null 2>&1; then
        print_info "Installing the tunnel servers (can take a few minutes)..."
        out=$(DN_TIMEOUT=900 dn install --mode multi 2>&1) || {
            rc=0
            out=$(DN_TIMEOUT=900 dn install --mode multi --force 2>&1) || rc=$?
        }
        if ((rc != 0)); then
            print_fail "dnstm could not install its tunnel servers:"
            show_tail "$out" 12
            print_info "Fix the cause, then run this again."
            exit 1
        fi
        print_ok "Tunnel servers installed"
    fi
    out=$(DN_TIMEOUT=20 dn router mode 2>&1)
    if [[ "$out" != *[Mm]ulti* ]]; then
        if ! out=$(DN_TIMEOUT=120 dn router mode multi 2>&1); then
            print_fail "Could not switch dnstm to multi-tunnel mode:"
            show_tail "$out"
            exit 1
        fi
        refresh_noiz_tunnels
        print_ok "Switched dnstm to multi-tunnel mode"
    fi
}

step_firewall() {
    local fw=""
    print_step 6 "Firewall"
    if have ufw && grep -q '^Status: active' <<<"$(LC_ALL=C ufw status 2>/dev/null)"; then
        fw="ufw"
        grep -qE '^53(/udp)?[[:space:]]+(\(v6\)[[:space:]]+)?ALLOW' <<<"$(LC_ALL=C ufw status 2>/dev/null)" ||
            ufw allow 53/udp >/dev/null 2>&1 || print_warn "Could not open port 53/udp in ufw"
    elif have firewall-cmd && firewall-cmd --state >/dev/null 2>&1; then
        fw="firewalld"
        if ! firewall-cmd --query-port=53/udp >/dev/null 2>&1; then
            firewall-cmd --add-port=53/udp --permanent >/dev/null 2>&1
            firewall-cmd --add-port=53/udp >/dev/null 2>&1 || print_warn "Could not open port 53/udp in firewalld"
        fi
    fi
    if [[ -n "$fw" ]]; then
        print_ok "Port 53 (UDP) is open in ${fw}"
    elif own_nft_firewall; then
        print_warn "This server has its own nftables rules that drop traffic by default."
        print_warn "Allow port 53 (UDP) there, or no tunnel can work."
    else
        print_ok "Port 53 (UDP) is open on this server"
    fi
    print_info "If your hosting provider has a firewall in its web panel, open port 53 UDP there too."
}

# own_nft_firewall - input is dropped by rules that are not made by iptables
own_nft_firewall() {
    have nft || return 1
    nft list ruleset 2>/dev/null | awk '
        $1 == "table" {ours = ($2 == "ip" || $2 == "ip6") && $3 == "filter"}
        /hook input/ && /policy drop/ && !ours {drop = 1}
        /dport/ && /(^|[^0-9])53([^0-9]|$)/ && /accept/ {open = 1}
        END {exit !(drop && !open)}'
}

step_create_tunnels() {
    print_step 7 "Create Tunnels"
    if ! create_tunnel_set; then
        print_fail "No tunnel could be created."
        exit 1
    fi
    ((SET_FAILED == 0)) || print_warn "${SET_FAILED} tunnel(s) could not be created. Run this setup again to retry."
}

step_start_services() {
    print_step 8 "Start Services"
    finish_tunnels
    repair_services
    if ! unit_active dnstm-dnsrouter.service; then
        DN_TIMEOUT=120 dn router start >/dev/null 2>&1
        sleep 2
        load_tunnels
    fi
    if unit_active dnstm-dnsrouter.service; then
        print_ok "DNS Router is running"
    else
        print_fail "DNS Router is not running. See: journalctl -u dnstm-dnsrouter -n 30"
    fi
    report_tunnels "${SET_TAGS[@]}"
}

step_socks() {
    print_step 9 "SOCKS Proxy"
    if ! detect_socks; then
        print_fail "The SOCKS proxy of dnstm was not found. Run: ${SELF_CMD} --diag"
        return 1
    fi
    if [[ "$HAD_TUNNELS" == true ]]; then
        if [[ "$SOCKS_AUTH" == true ]]; then
            print_ok "Keeping the SOCKS login that is set (user: ${SOCKS_USER})"
        else
            print_ok "Keeping the SOCKS proxy as it is, without a password"
        fi
        print_info "Change it with: ${SELF_CMD} --manage"
        return 0
    fi
    print_dim "Without a login, anyone who knows a tunnel domain can use your server"
    print_dim "as a proxy. A login is recommended."
    if confirm "Enable SOCKS5 authentication?" "y"; then
        printf '\n'
        ask_socks_login
    else
        disable_socks_login
    fi
}

step_ssh_user() {
    local name pass users
    print_step 10 "SSH Tunnel User (Optional)"
    print_dim "The SSH tunnels (s, ds, z, vz) need a restricted user that can only forward ports."
    print_dim "You can share this login with everyone who uses the tunnels."
    users=$(ssh_tunnel_users | cut -f1 | paste -sd' ')
    if [[ -n "$users" ]]; then
        load_ssh_credentials
        prepare_ssh_tunnels || return 1
        print_ok "Existing SSH tunnel users: ${users}"
        confirm "Add another user or change a password?" "n" || return 0
    elif ! confirm "Create an SSH tunnel user now?" "y"; then
        print_warn "The SSH tunnels will not work until you add a user with: ${SELF_CMD} --users"
        return 0
    fi
    printf '\n'
    [[ -n "$users" ]] || prepare_ssh_tunnels || return 1
    while true; do
        ask name "Enter username for SSH tunnel user" "tunnel"
        if ! valid_ssh_user "$name"; then
            print_fail "Use 1-31 characters: lower-case letters, digits, dash, underscore; start with a letter."
            continue
        fi
        ssh_name_is_free "$name" || continue
        ask_ssh_password pass
        save_ssh_user "$name" "$pass" && return 0
        confirm "Try again?" "y" || return 1
        printf '\n'
    done
}

TESTS_FAILED=0 STEPS_FAILED=0
test_result() {
    if [[ "$1" == pass ]]; then
        print_ok "$2"
    else
        print_fail "$2"
        TESTS_FAILED=$((TESTS_FAILED + 1))
    fi
}

# run_tests - checks the tunnels in SET_TAGS and counts TESTS_FAILED
run_tests() {
    local ip tag domain="" domains=() port rc
    TESTS_FAILED=0
    if [[ -n "$SOCKS_PORT" ]]; then
        if ip=$(socks_request with); then
            test_result pass "SOCKS proxy: works (exit IP: ${ip})"
            if [[ "$SOCKS_AUTH" == true ]]; then
                if socks_request without >/dev/null; then
                    test_result fail "SOCKS login: the proxy also works without a password"
                else
                    test_result pass "SOCKS login: requests without a password are refused"
                fi
            fi
        else
            test_result fail "SOCKS proxy: no connection to the internet through 127.0.0.1:${SOCKS_PORT}"
        fi
    fi
    load_tunnels
    if report_tunnels "${SET_TAGS[@]}"; then :; else TESTS_FAILED=$((TESTS_FAILED + 1)); fi

    for tag in "${SET_TAGS[@]}"; do
        domains+=("${T_DOMAIN[$tag]}")
        [[ "${T_KIND[$tag]}" != slip && -z "$domain" ]] && domain="${T_DOMAIN[$tag]}"
    done
    if [[ -n "$domain" ]]; then
        if router_answers "$domain"; then
            test_result pass "DNS Router: answers on port 53"
        else
            test_result fail "DNS Router: no answer on port 53. See: journalctl -u dnstm-dnsrouter -n 30"
        fi
    fi
    if [[ -n "$SSH_USER" ]]; then
        port=$(sshd_port)
        if sshd_answers "$port" && is_tunnel_user "$SSH_USER"; then
            test_result pass "SSH: server answers on port ${port}, tunnel user '${SSH_USER}' exists"
        else
            test_result fail "SSH: the server does not answer on 127.0.0.1:${port}"
        fi
    fi

    print_info "Checking the DNS records..."
    check_dns_records "${domains[@]}"
    rc=$?
    if ((rc == 0)); then
        print_ok "DNS records: all point to this server"
        if [[ -n "$domain" ]]; then
            if internet_reaches_us "$domain"; then
                print_ok "Internet: public resolvers reach this server"
            else
                print_warn "Internet: public resolvers get no answer from this server yet."
                print_warn "Open port 53 UDP in the firewall of your hosting provider. New records can take some minutes."
            fi
        fi
    elif ((rc == 1)); then
        print_warn "DNS records: not right yet. New records can take some minutes; check again with: ${SELF_CMD} --diag"
    else
        print_warn "DNS records: could not check them. Try later with: ${SELF_CMD} --diag"
    fi
    printf '\n'
    if ((STEPS_FAILED > 0)); then
        print_fail "${STEPS_FAILED} step(s) of the setup failed, see above"
    elif ((TESTS_FAILED == 0)); then
        print_ok "All server tests passed"
    else
        print_fail "${TESTS_FAILED} test(s) failed"
    fi
}

step_summary() {
    local tag
    print_step 12 "Summary"
    if ((TESTS_FAILED == 0 && SET_FAILED == 0 && STEPS_FAILED == 0)); then
        print_double_box "${BOLD}${GREEN}" "SETUP COMPLETE!"
    else
        print_double_box "${BOLD}${YELLOW}" "SETUP FINISHED WITH PROBLEMS" "See the messages above"
    fi
    print_section "Server Information"
    printf '  Server IP:     %s%s%s\n' "$GREEN" "$SERVER_IP" "$NC"
    printf '  Domain:        %s%s%s\n\n' "$GREEN" "$DOMAIN" "$NC"
    print_section "Tunnel Endpoints"
    for tag in "${SET_TAGS[@]}"; do
        printf '  %-22s %s%s%s\n' "$(kind_name "${T_KIND[$tag]}") + ${T_BACKEND[$tag]^^}:" "$GREEN" "${T_DOMAIN[$tag]}" "$NC"
    done
    printf '\n'
    print_public_keys "${SET_TAGS[@]}"
    print_share_links "${SET_TAGS[@]}"
    print_socks_login
    print_ssh_login
    print_resolvers
    print_section "Client App"
    printf '  SlipNet (Android): https://github.com/anonvector/SlipNet/releases\n\n'
    print_section "Next Steps"
    cat <<EOF
  ${GREEN}sudo dnstm-setup --manage${NC}   Menu: tunnels, domains, users, Xray, MTU, updates
  ${GREEN}sudo dnstm-setup --status${NC}   Show the share links again
  ${GREEN}sudo dnstm-setup --diag${NC}     Find out why something does not work

  ${DIM}Setup by dnstm-setup v${VERSION} — SamNet Technologies${NC}
  ${DIM}https://github.com/SamNet-dev/dnstm-setup${NC}

EOF
}

print_ssh_login() {
    print_section "SSH Tunnel User"
    if [[ -n "$SSH_USER" && -n "$SSH_PASS" ]]; then
        printf '  Username:  %s%s%s\n' "$GREEN" "$SSH_USER" "$NC"
        printf '  Password:  %s%s%s\n\n' "$GREEN" "$SSH_PASS" "$NC"
    else
        printf '  %sNot known — SSH tunnels need a user. Add one with:%s %s --users\n\n' "$YELLOW" "$NC" "$SELF_CMD"
    fi
}

# install_to_path - makes "dnstm-setup" work from anywhere
install_to_path() {
    local tmp
    [[ "$SCRIPT_FILE" == "$INSTALL_PATH" ]] && return 0
    tmp=$(mktemp "${INSTALL_PATH}.new.XXXXXX") || return 1
    if [[ -n "$SCRIPT_FILE" ]]; then
        cat "$SCRIPT_FILE" >"$tmp"
    else
        fetch "$REPO_RAW_URL" "$tmp" # this script was piped into bash
    fi
    if script_is_complete "$tmp" && chmod 755 "$tmp" && mv -f "$tmp" "$INSTALL_PATH"; then
        print_ok "Installed the command dnstm-setup (try: sudo dnstm-setup --manage)"
        return 0
    fi
    rm -f "${tmp:?}"
    print_warn "Could not install the command dnstm-setup"
}

HAD_TUNNELS=false
do_setup() {
    banner
    print_dim "Tip: Press 'h' at any prompt for help"
    step_preflight
    have dnstm && load_tunnels && ((${#TAGS[@]} > 0)) && HAD_TUNNELS=true

    print_step 2 "Domain Configuration"
    ask_domain "Enter your domain (e.g. example.com)"
    printf '\n'
    print_ok "Using domain: ${BOLD}${DOMAIN}${NC}"

    print_step 3 "DNS Records"
    setup_dns_records || exit 1

    step_free_port53
    step_install_dnstm
    step_firewall
    step_create_tunnels
    step_start_services
    step_socks || STEPS_FAILED=$((STEPS_FAILED + 1))
    step_ssh_user || STEPS_FAILED=$((STEPS_FAILED + 1))
    print_step 11 "Tests"
    run_tests
    install_to_path
    step_summary
    ((TESTS_FAILED == 0 && SET_FAILED == 0 && STEPS_FAILED == 0))
}

# ─── --add-domain ──────────────────────────────────────────────────────────────

do_add_domain() {
    banner
    require_root --add-domain
    require_dnstm
    print_header "Add a Domain"
    print_info "The new domain gets its own 8 tunnels. The tunnels you have keep running."
    printf '\n'
    load_tunnels_or_explain || return 1
    want_multi_mode || return 1
    for_tools || return 1
    need_server_ip
    printf '\n'
    if [[ -n "${1:-}" ]]; then
        DOMAIN=$(normalize_domain "$1")
        valid_domain "$DOMAIN" || die "'${1}' is not a valid domain name (example: example.com)"
    else
        ask_domain "Enter the domain to add (e.g. backup-domain.com)"
    fi
    print_ok "Using domain: ${BOLD}${DOMAIN}${NC}"
    printf '\n'
    setup_dns_records || return 1
    printf '\n'
    print_info "Creating tunnels..."
    create_tunnel_set || {
        print_fail "No tunnel could be created for ${DOMAIN}."
        return 1
    }
    finish_tunnels
    refresh_noiz_tunnels
    detect_socks
    load_ssh_credentials
    run_tests
    printf '\n'
    print_public_keys "${SET_TAGS[@]}"
    print_share_links "${SET_TAGS[@]}"
    if ((TESTS_FAILED == 0 && SET_FAILED == 0)); then
        print_ok "${DOMAIN} is ready"
        return 0
    fi
    print_warn "${DOMAIN} was added, but not everything works yet. See the messages above."
    return 1
}

# for_tools - programs the actions need, for servers set up by older versions
for_tools() {
    ensure_tool jq jq && ensure_tool dig bind9-dnsutils dnsutils
}

# ─── --add-tunnel ──────────────────────────────────────────────────────────────

do_add_tunnel() {
    local choice kind backend domain base sub tag suggestion input n
    banner
    require_root --add-tunnel
    require_dnstm
    print_header "Add a Tunnel"
    load_tunnels_or_explain || return 1
    want_multi_mode || return 1
    print_tunnel_table
    printf '\n  %sTransport:%s\n' "$BOLD" "$NC"
    printf '  %s1)%s  Slipstream  %s(QUIC + TLS, faster ~63 KB/s)%s\n' "$BOLD" "$NC" "$DIM" "$NC"
    printf '  %s2)%s  DNSTT       %s(Noise + Curve25519, ~42 KB/s)%s\n' "$BOLD" "$NC" "$DIM" "$NC"
    printf '  %s3)%s  NoizDNS     %s(DPI-resistant DNSTT fork)%s\n' "$BOLD" "$NC" "$DIM" "$NC"
    printf '  %s4)%s  VayDNS      %s(optimized DNSTT fork)%s\n\n' "$BOLD" "$NC" "$DIM" "$NC"
    while true; do
        ask choice "Select transport (1-4, 0 to cancel)" "1"
        case "$choice" in
            1) kind=slip base=slip ;;
            2) kind=dnstt base=dnstt ;;
            3) kind=noiz base=noiz ;;
            4) kind=vay base=vay ;;
            0) return 0 ;;
            *)
                print_warn "Please enter a number from 0 to 4."
                continue
                ;;
        esac
        break
    done
    printf '\n  %sBackend:%s\n' "$BOLD" "$NC"
    printf '  %s1)%s  SOCKS  %s(through the SOCKS proxy)%s\n' "$BOLD" "$NC" "$DIM" "$NC"
    printf '  %s2)%s  SSH    %s(through an SSH tunnel user)%s\n\n' "$BOLD" "$NC" "$DIM" "$NC"
    while true; do
        ask choice "Select backend (1-2)" "1"
        case "$choice" in
            1) backend=socks ;;
            2) backend=ssh base="${base}-ssh" ;;
            *)
                print_warn "Please enter 1 or 2."
                continue
                ;;
        esac
        break
    done
    while true; do
        ask domain "Enter the full tunnel domain (e.g. t.example.com)"
        domain=$(normalize_domain "$domain")
        if ! valid_domain "$domain" || [[ "$domain" != *.*.* ]]; then
            print_fail "Enter a subdomain such as t.example.com."
        elif tag=$(tag_for_domain "$domain"); then
            print_fail "${domain} already has a tunnel (${tag})."
        else
            break
        fi
    done
    n=1
    while tag_exists "$(set_tag "$base" "$n")"; do n=$((n + 1)); done
    suggestion=$(set_tag "$base" "$n")
    while true; do
        ask tag "Enter a name (tag) for this tunnel" "$suggestion"
        tag=$(normalize_tag "$tag")
        if ! valid_tag "$tag"; then
            print_fail "Use 3-63 lower-case letters, digits and single dashes; start with a letter."
        elif tag_exists "$tag"; then
            print_fail "There already is a tunnel named ${tag}."
        else
            break
        fi
    done
    if [[ "$kind" != slip ]]; then
        while true; do
            ask input "MTU (512-1400)" "$DNSTT_MTU"
            DNSTT_MTU=$(parse_mtu "$input") && break
            DNSTT_MTU=1232
            print_fail "Enter a number from 512 to 1400."
        done
    fi
    printf '\n  %s + %s, %s, name %s\n' "$(kind_name "$kind")" "${backend^^}" "$domain" "$tag"
    confirm "Create this tunnel?" "y" || {
        print_info "Nothing changed."
        return 0
    }
    printf '\n'
    create_tunnel "$kind" "$backend" "$domain" "$tag" || return 1
    finish_tunnels
    report_tunnels "$tag"
    detect_socks
    load_ssh_credentials
    detect_server_ip
    sub="${domain%%.*}" base="${domain#*.}"
    printf '\n'
    print_section "Required DNS Records"
    printf '  Type: %sNS%s  |  Name: %s%s%s  |  Value: %sns.%s%s\n' "$GREEN" "$NC" "$GREEN" "$sub" "$NC" "$GREEN" "$base" "$NC"
    printf '  Type: %sA%s   |  Name: %sns%s  |  Value: %s%s%s  (proxy off)\n\n' "$GREEN" "$NC" "$GREEN" "$NC" "$GREEN" "${SERVER_IP:-this server}" "$NC"
    print_dim "Names are relative to ${base}."
    printf '\n'
    print_public_keys "$tag"
    print_share_links "$tag"
}

# ─── --remove-tunnel ───────────────────────────────────────────────────────────

do_remove_tunnel() {
    local tag="${1:-}" i choice
    banner
    require_root --remove-tunnel
    require_dnstm
    print_header "Remove a Tunnel"
    load_tunnels_or_explain || return 1
    if ((${#TAGS[@]} == 0)); then
        print_warn "There are no tunnels to remove."
        return 0
    fi
    if [[ -z "$tag" ]]; then
        for i in "${!TAGS[@]}"; do
            printf '  %s%2d)%s  %-18s %s(%s)%s\n' "$BOLD" "$((i + 1))" "$NC" "${TAGS[i]}" "$DIM" "${T_DOMAIN[${TAGS[i]}]}" "$NC"
        done
        printf '  %s 0)%s  Cancel\n\n' "$BOLD" "$NC"
        while true; do
            ask choice "Select a tunnel (0-${#TAGS[@]})" "0"
            [[ "$choice" == 0 ]] && return 0
            if [[ "$choice" =~ ^[0-9]{1,4}$ ]] && ((10#$choice >= 1 && 10#$choice <= ${#TAGS[@]})); then
                tag="${TAGS[$((10#$choice - 1))]}"
                break
            fi
            print_warn "Please enter a number from 0 to ${#TAGS[@]}."
        done
    elif ! tag_exists "$tag"; then
        print_fail "There is no tunnel named '${tag}'."
        print_info "Tunnels: ${TAGS[*]}"
        return 1
    fi
    print_warn "This deletes ${tag} (${T_DOMAIN[$tag]}) and its keys. Its share links stop working for good."
    confirm "Remove ${tag}?" "n" || {
        print_info "Nothing changed."
        return 0
    }
    printf '\n'
    local kind="${T_KIND[$tag]}" backend="${T_BACKEND[$tag]}" domain="${T_DOMAIN[$tag]}"
    delete_tunnel "$tag" || return 1
    [[ "$kind" == xray ]] && print_info "The Xray inbound itself was not removed${backend:+ (${backend//-/ port })}. Delete it in your panel or Xray config."
    print_info "You can delete the NS record of ${domain} now."
}

# ─── --users ───────────────────────────────────────────────────────────────────

# print_user_links <user> <password> - links of all SSH tunnels
print_user_links() {
    local tag ssh_tags=()
    SSH_USER="$1" SSH_PASS="$2"
    if ! have dnstm || ! load_tunnels; then return 0; fi
    for tag in "${TAGS[@]}"; do
        [[ "${T_BACKEND[$tag]}" == ssh ]] && ssh_tags+=("$tag")
    done
    if ((${#ssh_tags[@]} == 0)); then
        print_warn "There are no SSH tunnels. Add one with: ${SELF_CMD} --add-tunnel"
        return 0
    fi
    detect_socks
    printf '\n'
    print_share_links "${ssh_tags[@]}"
}

# ask_tunnel_user <question> - sets PICKED_USER. Returns 1 if there is none.
PICKED_USER=""
ask_tunnel_user() {
    local users default
    users=$(ssh_tunnel_users | cut -f1)
    if [[ -z "$users" ]]; then
        print_warn "There are no SSH tunnel users yet."
        return 1
    fi
    printf '  Users: %s%s%s\n' "$GREEN" "$(paste -sd' ' <<<"$users")" "$NC"
    default=$(head -n 1 <<<"$users")
    ask PICKED_USER "$1" "$default"
    is_tunnel_user "$PICKED_USER" && return 0
    print_fail "'${PICKED_USER}' is not an SSH tunnel user."
    return 1
}

do_manage_users() {
    local choice name pass users out
    banner
    require_root --users
    print_header "SSH Tunnel User Management"
    prepare_ssh_tunnels || return 1
    while true; do
        printf '\n'
        print_section "SSH Tunnel User Management"
        printf '  %s1)%s  List users\n' "$BOLD" "$NC"
        printf '  %s2)%s  Add user\n' "$BOLD" "$NC"
        printf '  %s3)%s  Change password\n' "$BOLD" "$NC"
        printf '  %s4)%s  Delete user\n' "$BOLD" "$NC"
        printf '  %s5)%s  Show share links for a user\n' "$BOLD" "$NC"
        printf '  %s0)%s  Back\n\n' "$BOLD" "$NC"
        ask choice "Select (0-5)" "0"
        printf '\n'
        case "$choice" in
            1)
                users=$(ssh_tunnel_users)
                if [[ -z "$users" ]]; then
                    print_warn "There are no SSH tunnel users yet."
                else
                    while IFS=$'\t' read -r name out; do
                        printf '  %s%s%s %s(%s)%s\n' "$GREEN" "$name" "$NC" "$DIM" "$out" "$NC"
                    done <<<"$users"
                fi
                ;;
            2)
                ask name "Enter username for the new tunnel user"
                if ! valid_ssh_user "$name"; then
                    print_fail "Use 1-31 characters: lower-case letters, digits, dash, underscore; start with a letter."
                    continue
                fi
                if is_tunnel_user "$name"; then
                    print_fail "'${name}' already exists. Use option 3 to change the password."
                    continue
                fi
                ssh_name_is_free "$name" || continue
                ask_ssh_password pass
                save_ssh_user "$name" "$pass" && print_user_links "$name" "$pass"
                ;;
            3)
                ask_tunnel_user "Enter username to change" || continue
                ask_ssh_password pass
                save_ssh_user "$PICKED_USER" "$pass" && print_user_links "$PICKED_USER" "$pass"
                ;;
            4)
                ask_tunnel_user "Enter username to delete" || continue
                confirm "Delete '${PICKED_USER}'? Clients with this login lose their connection" "n" || continue
                # An account with open connections cannot be deleted
                pkill -KILL -u "$PICKED_USER" 2>/dev/null
                out=$(ST_TIMEOUT=60 stun delete "$PICKED_USER" 2>&1)
                if is_tunnel_user "$PICKED_USER" || id "$PICKED_USER" >/dev/null 2>&1; then
                    print_fail "Could not delete '${PICKED_USER}':"
                    show_tail "$out"
                else
                    if load_ssh_credentials && [[ "$SSH_USER" == "$PICKED_USER" ]]; then
                        rm -f /etc/dnstm/ssh-credentials
                    fi
                    SSH_USER="" SSH_PASS=""
                    print_ok "Deleted '${PICKED_USER}'"
                fi
                ;;
            5)
                ask_tunnel_user "Enter username" || continue
                if load_ssh_credentials && [[ "$SSH_USER" == "$PICKED_USER" ]]; then
                    pass="$SSH_PASS"
                else
                    ask_hidden pass "Password of '${PICKED_USER}'"
                    [[ -n "$pass" ]] || continue
                fi
                print_user_links "$PICKED_USER" "$pass"
                ;;
            0) return 0 ;;
            *) print_warn "Please enter a number from 0 to 5." ;;
        esac
    done
}

# ─── --status ──────────────────────────────────────────────────────────────────

do_status() {
    local users conf
    banner
    require_root --status
    require_dnstm
    load_tunnels_or_explain || return 1
    detect_server_ip
    printf '  %sServer IP:%s %s%s%s   %sdnstm:%s %s\n\n' "$BOLD" "$NC" "$GREEN" "${SERVER_IP:-unknown}" "$NC" "$BOLD" "$NC" "$(dnstm_version)"
    print_section "Tunnels"
    print_tunnel_table
    if single_mode; then
        print_warn "dnstm is in single-tunnel mode: only one tunnel runs. Run all of them with: dnstm router mode multi"
    elif ! unit_active dnstm-dnsrouter.service; then
        print_fail "The DNS Router is not running. No tunnel can work without it."
    fi
    printf '\n'
    if detect_socks; then
        print_socks_login
    else
        print_warn "SOCKS proxy not found"
        printf '\n'
    fi
    load_ssh_credentials
    users=$(ssh_tunnel_users | cut -f1 | paste -sd' ')
    [[ -n "$users" ]] && printf '  SSH tunnel users: %s%s%s\n\n' "$GREEN" "$users" "$NC"
    if [[ -n "$SSH_USER" ]] || [[ "$users" != "" ]]; then print_ssh_login; fi
    print_public_keys "${TAGS[@]}"
    print_share_links "${TAGS[@]}"
    for conf in "$XRAY_CONF_DIR"/*.conf; do
        [[ -f "$conf" ]] && print_xray_client "$conf"
    done
    print_resolvers
    suggest_repair
}

# ─── --monitor ─────────────────────────────────────────────────────────────────

format_duration() {
    local s="$1"
    if ((s >= 86400)); then
        printf '%dd %dh' $((s / 86400)) $((s % 86400 / 3600))
    elif ((s >= 3600)); then
        printf '%dh %dm' $((s / 3600)) $((s % 3600 / 60))
    else
        printf '%dm %ds' $((s / 60)) $((s % 60))
    fi
}

# connections_to <port> - open connections to this port of this server
connections_to() { ss -H -tn state established "sport = :$1" 2>/dev/null | wc -l; }

do_monitor() {
    local unit name pid cpu rss since total=0 port
    banner
    require_root --monitor
    require_dnstm
    print_section "Services"
    printf '  %s%-20s %-8s %-7s %-9s %-10s %s%s\n' "$BOLD" "NAME" "PID" "CPU%" "MEM(MB)" "UPTIME" "STATUS" "$NC"
    for unit in $(service_units); do
        name="${unit%.service}"
        name="${name#dnstm-}"
        pid=$(systemctl show -p MainPID --value "$unit" 2>/dev/null)
        if ! unit_active "$unit" || [[ -z "$pid" || "$pid" == 0 ]]; then
            printf '  %-20s %-8s %-7s %-9s %-10s %s%s%s\n' "$name" - - - - "$RED" "$(systemctl is-active "$unit" 2>/dev/null)" "$NC"
            continue
        fi
        read -r cpu rss since < <(ps -p "$pid" -o %cpu=,rss=,etimes= 2>/dev/null)
        total=$((total + ${rss:-0}))
        printf '  %-20s %-8s %-7s %-9s %-10s %s%s%s\n' "$name" "$pid" "${cpu:--}" "$((${rss:-0} / 1024))" \
            "$(format_duration "${since:-0}")" "$GREEN" "running" "$NC"
    done
    printf '\n  Total memory: %s%s MB%s\n\n' "$GREEN" "$((total / 1024))" "$NC"
    print_section "Connections"
    if detect_socks; then
        printf '  SOCKS proxy (port %s):  %s%s%s\n' "$SOCKS_PORT" "$GREEN" "$(connections_to "$SOCKS_PORT")" "$NC"
    fi
    port=$(sshd_port)
    printf '  SSH server (port %s):   %s%s%s %s(with your own session)%s\n\n' "$port" "$GREEN" "$(connections_to "$port")" "$NC" "$DIM" "$NC"
    print_section "Recent Messages (last 20)"
    while IFS= read -r name; do
        printf '  %s%s%s\n' "$DIM" "$name" "$NC"
    done < <(journalctl -u 'dnstm-*' --no-pager -n 20 --no-hostname 2>/dev/null)
    printf '\n'
    print_dim "Live view: watch -n 5 ${SELF_CMD} --monitor"
    printf '\n'
}

# ─── --diag ────────────────────────────────────────────────────────────────────

DIAG_ISSUES=0
diag_fail() {
    print_fail "$1"
    [[ -n "${2:-}" ]] && printf '      %sFix: %s%s\n' "$DIM" "$2" "$NC"
    DIAG_ISSUES=$((DIAG_ISSUES + 1))
}

diag_section() { printf '\n  %s%s%s\n' "$BOLD" "$1" "$NC"; }

do_diag() {
    local file unit tag users out domains=() probe="" ip port rc list_ok=true has_ssh=false bin
    banner
    require_root --diag
    DIAG_ISSUES=0
    print_section "Tunnel Diagnostics"

    diag_section "1. Programs"
    for bin in dnstm dnstt-server slipstream-server vaydns-server noizdns-server sshtun-user; do
        file="${BIN_DIR}/${bin}"
        if [[ ! -e "$file" ]]; then
            if [[ "$bin" == dnstm ]]; then
                diag_fail "dnstm is not installed" "${SELF_CMD}"
                printf '\n'
                return 1
            fi
            print_dim "    ${bin} is not installed (only needed by its own tunnels)"
        elif [[ ! -x "$file" ]] || ! is_elf "$file" || ! runs_here "$file"; then
            diag_fail "${bin} is damaged or not for this system" "${SELF_CMD} --harden"
        else
            print_ok "${bin}"
        fi
    done
    if dnstm_is_current; then
        print_ok "dnstm version $(dnstm_version)"
    else
        print_warn "dnstm version $(dnstm_version) is old. Update with: ${SELF_CMD} --update"
    fi

    diag_section "2. Services"
    if ! load_tunnels; then
        diag_fail "dnstm cannot read its configuration:"
        show_tail "$LIST_ERROR"
        list_ok=false
    fi
    for unit in $(service_units); do
        if unit_active "$unit"; then
            print_ok "${unit%.service} is running"
        elif [[ "$(systemctl is-enabled "$unit" 2>/dev/null)" == disabled ]]; then
            print_warn "${unit%.service} is stopped and disabled"
        else
            diag_fail "${unit%.service} is not running" "systemctl restart ${unit%.service}; journalctl -u ${unit%.service} -n 30"
        fi
    done
    unit_exists dnstm-dnsrouter.service || diag_fail "The DNS Router service is missing" "${SELF_CMD}"
    [[ "$list_ok" == true && ${#TAGS[@]} -eq 0 ]] && diag_fail "There are no tunnels" "${SELF_CMD} --add-domain"
    for tag in "${TAGS[@]}"; do
        [[ "${T_BACKEND[$tag]}" == ssh ]] && has_ssh=true
        if [[ "${T_KIND[$tag]}" != slip && -z "$(tunnel_pubkey "$tag")" ]]; then
            diag_fail "${tag} has no public key file" "remove and add the tunnel again (${SELF_CMD} --manage)"
        fi
        domains+=("${T_DOMAIN[$tag]}")
        if [[ "${T_KIND[$tag]}" != slip && -z "$probe" && "${T_STATUS[$tag]}" == Running* ]]; then
            probe="${T_DOMAIN[$tag]}"
        fi
    done

    diag_section "3. SOCKS Proxy"
    if [[ "$list_ok" == false ]]; then
        print_dim "    Skipped, because dnstm cannot read its configuration"
    elif ! detect_socks; then
        diag_fail "The SOCKS proxy was not found" "${SELF_CMD} --update"
    elif ip=$(socks_request with); then
        print_ok "The proxy reaches the internet (exit IP: ${ip})"
        if [[ "$SOCKS_AUTH" != true ]]; then
            print_warn "The proxy has no password. Set one with: ${SELF_CMD} --manage"
        elif socks_request without >/dev/null; then
            diag_fail "The proxy also works without a password" "${SELF_CMD} --manage (Configure SOCKS auth)"
        fi
    else
        diag_fail "The proxy on 127.0.0.1:${SOCKS_PORT} cannot reach the internet" "${SELF_CMD} --harden"
    fi

    if [[ "$has_ssh" == true ]]; then
        diag_section "4. SSH Tunnels"
        port=$(sshd_port)
        if out=$(sshd -t 2>&1); then
            if sshd_answers "$port"; then
                print_ok "The SSH server answers on 127.0.0.1:${port}"
            else
                diag_fail "The SSH server does not answer on 127.0.0.1:${port}" "systemctl restart ssh; check your firewall rules for the lo interface"
            fi
        else
            diag_fail "The SSH server configuration has an error:"
            show_tail "$out"
        fi
        out=$(DN_TIMEOUT=20 dn backend status -t ssh 2>/dev/null)
        if [[ "$out" =~ Address:[[:space:]]*[0-9.]+:([0-9]+) ]] && ! sshd_answers "${BASH_REMATCH[1]}"; then
            diag_fail "dnstm sends SSH tunnels to port ${BASH_REMATCH[1]}, where no SSH server answers"
        fi
        users=$(ssh_tunnel_users | cut -f1 | paste -sd' ')
        if [[ -n "$users" ]]; then
            print_ok "Tunnel users: ${users}"
        else
            print_warn "There is no SSH tunnel user yet. Add one with: ${SELF_CMD} --users"
        fi
        if have fail2ban-client; then
            out=$(fail2ban-client status sshtunnel 2>/dev/null | sed -n 's/.*Banned IP list:[[:space:]]*//p')
            [[ -n "$out" ]] && print_warn "Banned addresses: ${out} (unban: fail2ban-client unban <address>)"
        fi
    fi

    diag_section "5. Port 53 and DNS"
    users=$(port53_users)
    if [[ "$users" == *dnstm* ]]; then
        print_ok "The DNS Router listens on port 53"
    elif single_mode && [[ -n "$users" ]]; then
        print_warn "dnstm is in single-tunnel mode: only one tunnel runs. Run all of them with: dnstm router mode multi"
    elif [[ -n "$users" ]]; then
        diag_fail "Port 53 is used by ${users}" "stop that program, then: dnstm router start"
    else
        diag_fail "Nothing listens on port 53" "dnstm router start"
    fi
    if ensure_tool dig bind9-dnsutils dnsutils; then
        if [[ -n "$probe" && "$users" == *dnstm* ]]; then
            if router_answers "$probe"; then
                print_ok "The tunnel for ${probe} answers"
            else
                diag_fail "The tunnel for ${probe} does not answer on this server" "dnstm router restart"
            fi
        fi
        detect_server_ip
        if ((${#domains[@]} > 0)); then
            check_dns_records "${domains[@]}"
            rc=$?
            if ((rc == 0)); then
                print_ok "All DNS records point to this server"
                if [[ -n "$probe" ]] && ! internet_reaches_us "$probe"; then
                    diag_fail "Public resolvers get no answer from this server" "open port 53 UDP in the firewall of your hosting provider"
                elif [[ -n "$probe" ]]; then
                    print_ok "Public resolvers reach this server"
                fi
            elif ((rc == 1)); then
                DIAG_ISSUES=$((DIAG_ISSUES + 1))
            else
                print_warn "Could not check all DNS records"
            fi
        fi
    fi
    if dns_works; then
        print_ok "This server can resolve domain names"
    else
        diag_fail "This server cannot resolve domain names" "check /etc/resolv.conf"
    fi

    diag_section "6. Setup"
    out=$(repair_reasons)
    if [[ -n "$out" ]]; then
        while IFS= read -r rc; do diag_fail "$rc"; done <<<"$out"
        printf '      %sFix: %s --harden%s\n' "$DIM" "$SELF_CMD" "$NC"
    else
        print_ok "Service settings are right"
    fi

    printf '\n'
    if ((DIAG_ISSUES == 0)); then
        print_ok "${GREEN}${BOLD}No problems found${NC}"
        print_dim "If a tunnel connects but no data arrives, try a lower MTU: ${SELF_CMD} --manage"
        printf '\n'
        return 0
    fi
    print_fail "${RED}${BOLD}Found ${DIAG_ISSUES} problem(s)${NC}"
    printf '\n'
    return 1
}

# ─── --harden (repair) ─────────────────────────────────────────────────────────

# repair_reasons - what is wrong with the service settings, one per line. Needs
# load_tunnels. Changes nothing.
repair_reasons() {
    local unit tag file old=0
    for unit in $(service_units); do
        file="${UNIT_DIR}/${unit}.d/20-hardening.conf"
        if [[ -f "$file" ]] && ! cmp -s "$file" <(hardening_text "$unit"); then
            if [[ "$unit" == dnstm-socks.service ]] && ! grep -q AF_NETLINK "$file"; then
                echo "Old hardening settings block the SOCKS proxy, so no SOCKS tunnel works"
            else
                old=$((old + 1))
            fi
        fi
    done
    for tag in "${TAGS[@]}"; do
        [[ -f "$(dropin_dir "$tag")/mtu-override.conf" ]] && dnstm_is_current && echo "${tag} has an MTU setting of an older version"
    done
    ((old == 0)) || echo "${old} service(s) have hardening settings of an older version"
    for tag in "${TAGS[@]}"; do
        [[ "${T_KIND[$tag]}" == noiz ]] || continue
        file="$(dropin_dir "$tag")/10-noizdns-binary.conf"
        if [[ ! -f "$file" ]]; then
            echo "${tag} runs the plain DNSTT server instead of NoizDNS"
        elif ! cmp -s "$file" <(noiz_dropin_text "$tag"); then
            echo "${tag} has old NoizDNS settings"
        fi
    done
    if unit_exists dnstm-socks.service && microsocks_is_ours; then
        echo "The old microsocks service is still installed"
    fi
    return 0
}

suggest_repair() {
    [[ -n "$(repair_reasons)" ]] || return 0
    print_warn "This server has settings of an older version that can break tunnels."
    print_warn "Repair them with: ${SELF_CMD} --harden"
    printf '\n'
}

# repair_services - brings an existing setup up to date with this version
repair_services() {
    local tag file mtu
    local -A by_mtu=()
    load_tunnels_or_explain || return 1
    if unit_exists dnstm-socks.service && microsocks_is_ours; then
        systemctl disable --now microsocks.service >/dev/null 2>&1
        rm -rf /etc/systemd/system/microsocks.service /etc/systemd/system/microsocks.service.d /usr/local/bin/microsocks
        systemctl daemon-reload
        print_ok "Removed microsocks (dnstm has its own SOCKS proxy now)"
    fi
    for tag in "${TAGS[@]}"; do
        # Earlier versions changed the MTU with a copy of the whole command,
        # which then also kept an old port and upstream
        file="$(dropin_dir "$tag")/mtu-override.conf"
        if [[ -f "$file" ]] && dnstm_is_current; then
            mtu=$(tunnel_mtu "$tag")
            by_mtu[$mtu]+=" $tag"
        fi
        file="$(dropin_dir "$tag")/10-xray-upstream.conf"
        if [[ -f "$file" ]] && grep -q -- '-udp :' "$file"; then
            sed -i 's/-udp :/-udp 127.0.0.1:/' "$file"
            systemctl daemon-reload
            systemctl try-restart "dnstm-${tag}.service"
        fi
    done
    for mtu in "${!by_mtu[@]}"; do
        # shellcheck disable=SC2086
        set_tunnel_mtu "$mtu" ${by_mtu[$mtu]} && print_ok "Kept MTU ${mtu} for${by_mtu[$mtu]}"
    done
    refresh_noiz_tunnels
    harden_services
    limit_logs
    relax_ssh_limits
    load_tunnels
}

do_harden() {
    local bad=0 unit
    banner
    require_root --harden
    require_dnstm
    print_header "Repair and Harden Services"
    restore_programs || return 1
    repair_services || return 1
    start_stopped_services
    for unit in $(service_units); do
        [[ "$(systemctl is-enabled "$unit" 2>/dev/null)" == enabled ]] || continue
        unit_active "$unit" && continue
        print_fail "${unit%.service} is not running. See: journalctl -u ${unit%.service} -n 30"
        bad=$((bad + 1))
    done
    if detect_socks && ! socks_request with >/dev/null; then
        print_fail "The SOCKS proxy still cannot reach the internet. Run: ${SELF_CMD} --diag"
        bad=$((bad + 1))
    fi
    if ! dnstm_is_current; then
        print_warn "dnstm $(dnstm_version) is old. Update it with: ${SELF_CMD} --update"
    fi
    ((bad == 0)) && print_ok "All services are up to date and running"
    printf '\n'
    return $((bad > 0))
}

# ─── --cleanup ─────────────────────────────────────────────────────────────────

do_cleanup() {
    local file
    banner
    require_root --cleanup
    print_header "Disk Space Cleanup"
    printf '  This will:\n'
    printf '    1. Empty /var/log/syslog and /var/log/syslog.1\n'
    printf '    2. Shrink the system journal to 100 MB\n'
    printf '    3. Limit how much tunnels can log from now on\n'
    confirm "Continue?" "y" || {
        print_info "Nothing changed."
        return 0
    }
    printf '\n'
    print_info "Free space before: $(df -Ph / | awk 'NR == 2 {print $4}')"
    for file in /var/log/syslog /var/log/syslog.1; do
        [[ -f "$file" ]] && : >"$file" && print_ok "Emptied ${file}"
    done
    journalctl --rotate >/dev/null 2>&1
    journalctl --vacuum-size=100M >/dev/null 2>&1 && print_ok "Shrank the system journal"
    limit_logs
    if have dnstm; then harden_services; fi
    print_info "Free space now: $(df -Ph / | awk 'NR == 2 {print $4}')"
    printf '\n'
}

# ─── --update ──────────────────────────────────────────────────────────────────

# script_is_complete <file> - a whole and valid copy of this script
script_is_complete() {
    [[ "$(head -n 1 "$1" 2>/dev/null)" == '#!/usr/bin/env bash' ]] &&
        grep -q '^VERSION="[0-9.]*"$' "$1" &&
        [[ "$(tail -n 1 "$1")" == "# end of dnstm-setup" ]] &&
        bash -n "$1" 2>/dev/null
}

# do_update - exits with EXIT_REEXEC after the script replaced itself
do_update() {
    local tmp latest out target replaced=false
    banner
    require_root --update
    print_header "Update"
    tmp=$(mktemp) || return 1
    print_info "Checking for a new version of dnstm-setup..."
    if ! fetch "$REPO_RAW_URL" "$tmp"; then
        rm -f "${tmp:?}"
        print_fail "Could not reach GitHub. Check the network and try again."
        return 1
    fi
    sed -i 's/\r$//' "$tmp"
    latest=$(sed -n 's/^VERSION="\([0-9.]*\)"$/\1/p' "$tmp" | head -n 1)
    if [[ -z "$latest" ]] || { ! ver_ge "$VERSION" "$latest" && ! script_is_complete "$tmp"; }; then
        rm -f "${tmp:?}"
        print_fail "The download is not complete. Please try again."
        return 1
    fi
    printf '  Current version:  %sv%s%s\n' "$YELLOW" "$VERSION" "$NC"
    printf '  Latest version:   %sv%s%s\n\n' "$GREEN" "$latest" "$NC"
    if ver_ge "$VERSION" "$latest"; then
        print_ok "dnstm-setup is up to date."
        if [[ -n "$SCRIPT_FILE" && -f "$INSTALL_PATH" ]] && ! cmp -s "$SCRIPT_FILE" "$INSTALL_PATH"; then
            install_to_path
        fi
    elif confirm "Update dnstm-setup to v${latest}?" "y"; then
        for target in "$SCRIPT_FILE" "$INSTALL_PATH"; do
            [[ -n "$target" && -f "$target" ]] || continue
            # Write next to the target and rename: bash still reads the old file
            if cp "$tmp" "${target}.new.$$" && chmod 755 "${target}.new.$$" && mv -f "${target}.new.$$" "$target"; then
                print_ok "Updated ${target}"
                replaced=true
            else
                rm -f "${target:?}.new.$$"
                print_fail "Could not write ${target}"
            fi
        done
    fi
    rm -f "${tmp:?}"
    if [[ "$replaced" == true ]]; then
        printf '\n'
        print_info "Starting v${latest}..."
        exit "$EXIT_REEXEC"
    fi

    have dnstm || return 0
    printf '\n'
    print_info "Checking dnstm and its tunnel servers..."
    restore_programs || return 1
    out=$(DN_TIMEOUT=60 dn update --check 2>&1) || {
        print_warn "Could not check for dnstm updates:"
        show_tail "$out"
        return 1
    }
    if [[ "$out" == *"up to date"* ]]; then
        print_ok "dnstm $(dnstm_version) and its tunnel servers are up to date."
    else
        show_tail "$out" 12
        print_info "The update keeps tunnels, keys and logins. Tunnels stop for a moment."
        if confirm "Update dnstm now?" "y"; then
            update_dnstm || return 1
            repair_services
        fi
    fi
    load_tunnels && suggest_repair
    return 0
}

# ─── --uninstall ───────────────────────────────────────────────────────────────

# ssh_was_set_up - the settings or accounts of sshtun-user are on this server
ssh_was_set_up() {
    [[ -f /etc/ssh/sshd_config.d/99-tunnel-base.conf ]] ||
        grep -qs ':SSH tunnel only (' /etc/passwd
}

do_uninstall() {
    local out rc=0 users unit had_microsocks=false nat4="" nat6=""
    banner
    require_root --uninstall
    print_header "Uninstall"
    users=$(ssh_tunnel_users | cut -f1 | paste -sd' ')
    printf '  %sThis removes from this server:%s\n' "$YELLOW" "$NC"
    printf '    - All tunnels with their keys, the DNS Router and the SOCKS proxy\n'
    printf '    - dnstm, its tunnel servers and /etc/dnstm\n'
    printf '    - SSH tunnel users%s and their SSH server settings\n' "${users:+ (${users})}"
    printf '    - The settings and the command dnstm-setup\n'
    printf '\n  Share links stop working for good. DNS records and Xray stay.\n'
    confirm "Are you sure you want to uninstall everything?" "n" || {
        print_info "Nothing changed."
        return 0
    }
    printf '\n'
    if ssh_was_set_up; then
        # "dnstm uninstall" deletes the tool, but not the accounts
        ensure_sshtun_user || {
            print_info "It is needed to delete the SSH tunnel users. Nothing was removed; try again later."
            return 1
        }
        users=$(ssh_tunnel_users | cut -f1 | paste -sd' ')
        for unit in $users; do
            pkill -KILL -u "$unit" 2>/dev/null
            systemctl reset-failed "user@$(id -u "$unit").service" 2>/dev/null
        done
        # Users first: without the sshd settings they would be normal accounts
        out=$(ST_TIMEOUT=120 stun uninstall users 2>&1)
        users=$(ssh_tunnel_users | cut -f1 | paste -sd' ')
        if [[ -n "$users" ]]; then
            print_fail "Could not delete the SSH tunnel users: ${users}"
            show_tail "$out"
            print_info "Their restrictions stay. Delete them with 'sshtun-user delete <name>', then run this again."
            return 1
        fi
        out=$(ST_TIMEOUT=120 stun uninstall config 2>&1)
        if [[ -f /etc/ssh/sshd_config.d/99-tunnel-base.conf ]]; then
            print_fail "Could not remove the SSH server settings of the tunnel users:"
            show_tail "$out"
            return 1
        fi
        rm -f /etc/ssh/sshd_config.d/50-dnstm-compat.conf /etc/ssh/sshd_config.dnstm-backup
        rm -f /etc/fail2ban/jail.d/zz-dnstm-admin.local
        if grep -qs 'Generated by sshtun-user' /etc/fail2ban/jail.d/sshtunnel.conf; then
            rm -f /etc/fail2ban/jail.d/sshtunnel.conf
        fi
        systemctl try-restart fail2ban 2>/dev/null
        sleep 1
        if [[ "$(systemctl is-enabled fail2ban 2>/dev/null)" == enabled ]] && ! unit_active fail2ban; then
            # Debian 12 has no log file for its default jail, so it cannot run by itself
            systemctl disable fail2ban >/dev/null 2>&1
            systemctl reset-failed fail2ban 2>/dev/null
            print_info "Turned off fail2ban: it has no settings of its own that work on this system"
        fi
        sshd -t 2>/dev/null && ssh_reload
        print_ok "Removed SSH tunnel users and their settings"
    fi
    rm -f /usr/local/bin/sshtun-user
    microsocks_is_ours && had_microsocks=true
    if have dnstm; then
        # Before 0.8 it empties the port forwarding rules of the whole server,
        # also those of Docker
        if ! dnstm_is_current; then
            nat4=$(iptables-save -t nat 2>/dev/null | grep -v -- '--dport 53 ')
            nat6=$(ip6tables-save -t nat 2>/dev/null | grep -v -- '--dport 53 ')
        fi
        out=$(DN_TIMEOUT=300 dn uninstall --force 2>&1) || rc=$?
        if ((rc != 0)); then
            print_warn "dnstm reported a problem while it was removed:"
            show_tail "$out"
        fi
        [[ "$nat4" != *"-A "* ]] || iptables-restore -T nat <<<"$nat4" 2>/dev/null
        [[ "$nat6" != *"-A "* ]] || ip6tables-restore -T nat <<<"$nat6" 2>/dev/null
    fi
    # Whatever is left, also when dnstm itself is broken or gone
    for unit in $(service_units); do
        systemctl disable --now "$unit" >/dev/null 2>&1
        rm -f "/etc/systemd/system/${unit:?}"
    done
    find "$UNIT_DIR" -maxdepth 1 -type d -name 'dnstm-*.service.d' -exec rm -rf {} +
    if [[ "$had_microsocks" == true ]]; then
        rm -rf /etc/systemd/system/microsocks.service.d
        rm -f /usr/local/bin/microsocks
    fi
    systemctl daemon-reload
    systemctl reset-failed 'dnstm-*' microsocks.service 2>/dev/null
    rm -f /usr/local/bin/dnstm /usr/local/bin/noizdns-server /usr/local/bin/vaydns-server \
        /usr/local/bin/dnstt-server /usr/local/bin/slipstream-server
    rm -rf /etc/dnstm
    if id dnstm >/dev/null 2>&1; then userdel dnstm 2>/dev/null; fi
    print_ok "Removed dnstm, the tunnels and their services"
    if [[ -f "$RSYSLOG_FILTER" ]]; then
        rm -f /etc/rsyslog.d/10-dnstm-suppress.conf
        systemctl try-restart rsyslog 2>/dev/null
    fi
    if [[ -f "$JOURNALD_DROPIN" ]]; then
        rm -f /etc/systemd/journald.conf.d/10-dnstm-limit.conf
        rmdir /etc/systemd/journald.conf.d 2>/dev/null
        systemctl restart systemd-journald 2>/dev/null
    fi
    restore_dns_state
    rm -rf /var/lib/dnstm-setup
    rm -f /usr/local/bin/dnstm-setup
    hash -r
    printf '\n'
    print_ok "Uninstall complete."
    print_info "Not removed: DNS records at your DNS provider, Xray or 3x-ui, and packages (jq, fail2ban)."
    printf '\n'
}

# ─── Xray ──────────────────────────────────────────────────────────────────────
#
# An Xray tunnel is a DNSTT tunnel whose backend is an Xray inbound on
# 127.0.0.1. The client (SlipNet) opens a local port that leads straight to that
# inbound, so the Xray link given to clients points to 127.0.0.1.

XRAY_PROTOCOL="" XRAY_PORT="" XRAY_CREDENTIAL="" XRAY_PANEL=""

# SlipNet's profile has its own proxy on port 1080, and the raw DNSTT port that
# Xray clients need is the next one.
SLIPNET_RAW_PORT=1081

# xray_client_uri <protocol> <uuid or password> <name>
xray_client_uri() {
    local protocol="$1" cred="$2" name="$3" host="127.0.0.1" port="$SLIPNET_RAW_PORT" json
    case "$protocol" in
        vless) printf 'vless://%s@%s:%s?encryption=none&type=tcp&security=none#%s' "$cred" "$host" "$port" "$name" ;;
        trojan) printf 'trojan://%s@%s:%s?type=tcp&security=none#%s' "$cred" "$host" "$port" "$name" ;;
        shadowsocks)
            printf 'ss://%s@%s:%s#%s' "$(printf 'chacha20-ietf-poly1305:%s' "$cred" | base64 -w0 | tr '+/' '-_' | tr -d '=')" \
                "$host" "$port" "$name"
            ;;
        vmess)
            json=$(printf '{"v":"2","ps":"%s","add":"%s","port":"%s","id":"%s","aid":"0","scy":"auto","net":"tcp","type":"none","host":"","path":"","tls":""}' \
                "$name" "$host" "$port" "$cred")
            printf 'vmess://%s' "$(printf '%s' "$json" | base64 -w0)"
            ;;
    esac
}

# print_xray_client <conf file> - the links for an Xray tunnel
print_xray_client() {
    local line key value tag="" protocol="" port="" cred="" panel="" domain=""
    # Read, not sourced: values are plain words, as "printf %q" left them
    while IFS= read -r line; do
        key="${line%%=*}" value="${line#*=}"
        value="${value//\'/}"
        [[ -n "$value" ]] || continue
        case "$key" in
            XRAY_TAG) tag="$value" ;;
            XRAY_PROTOCOL) protocol="$value" ;;
            XRAY_PORT) port="$value" ;;
            XRAY_UUID | XRAY_PASSWORD) cred="$value" ;;
            XRAY_PANEL) panel="$value" ;;
            XRAY_DOMAIN) domain="$value" ;;
        esac
    done <"$1"
    [[ -n "$tag" && -n "$protocol" && -n "$cred" ]] || return 0
    print_section "Xray Tunnel ${tag}"
    printf '  Domain:    %s%s%s\n' "$GREEN" "$domain" "$NC"
    printf '  Inbound:   %s%s%s on 127.0.0.1:%s %s(%s)%s\n' "$GREEN" "$protocol" "$NC" "$port" "$DIM" "$panel" "$NC"
    printf '  Link for the Xray client app (NekoBox, v2rayNG):\n'
    printf '  %s%s%s\n\n' "$GREEN" "$(xray_client_uri "$protocol" "$cred" "DNSTT-${protocol}")" "$NC"
}

save_xray_conf() {
    local uuid="" password=""
    case "$XRAY_PROTOCOL" in
        vless | vmess) uuid="$XRAY_CREDENTIAL" ;;
        *) password="$XRAY_CREDENTIAL" ;;
    esac
    mkdir -p "$XRAY_CONF_DIR" && chmod 700 "$XRAY_CONF_DIR"
    printf 'XRAY_TAG=%s\nXRAY_PORT=%s\nXRAY_PROTOCOL=%s\nXRAY_UUID=%s\nXRAY_PASSWORD=%s\nXRAY_PANEL=%s\nXRAY_DOMAIN=%s\n' \
        "$1" "$XRAY_PORT" "$XRAY_PROTOCOL" "$uuid" "$password" "$XRAY_PANEL" "$2" |
        write_if_changed "${XRAY_CONF_DIR}/$1.conf" 600
    ((PIPESTATUS[1] != 2))
}

# ─── 3x-ui Panel ───────────────────────────────────────────────────────────────

XUI_CMD=() XUI_URL="" XUI_HOST="" XUI_AUTH="" XUI_JAR="" XUI_BODY="" XUI_INBOUND=""

xui() { timeout 30 "${XUI_CMD[@]}" "$@" </dev/null 2>/dev/null; }

xui_setting() { xui setting "$1" | sed -n "s/^$2:[[:space:]]*//p" | head -n 1; }

# find_3xui - sets XUI_CMD if a panel is installed on this server. Returns 1 if
# there is none, 2 if there is one that cannot be used.
find_3xui() {
    local id
    XUI_CMD=()
    if [[ -x "$XUI_BIN" ]]; then
        XUI_CMD=("$XUI_BIN")
        return 0
    fi
    if have docker; then
        id=$(docker ps --format '{{.ID}} {{.Image}}' 2>/dev/null | awk 'tolower($2) ~ /x-ui/ {print $1; exit}')
        if [[ -z "$id" && -n "$(docker ps -a --format '{{.Image}}' 2>/dev/null | grep -i x-ui)" ]]; then
            print_warn "3x-ui is in a Docker container that is stopped. Start the container first."
            return 2
        fi
    fi
    if [[ -z "${id:-}" ]]; then
        [[ -e /etc/x-ui/x-ui.db ]] || return 1
        print_warn "There is a 3x-ui database (/etc/x-ui/x-ui.db), but the panel is not installed."
        print_info "Install 3x-ui again to keep using it, or move the database away for a new panel."
        return 2
    fi
    if [[ "$(docker inspect -f '{{.HostConfig.NetworkMode}}' "$id" 2>/dev/null)" != host ]]; then
        print_warn "3x-ui runs in a Docker container without host networking, so tunnels cannot reach its inbounds."
        print_info "Start the container with 'network_mode: host' to use it here."
        return 2
    fi
    XUI_CMD=(docker exec -i "$id" /app/x-ui)
}

# curl_line <option> <value> - a line for "curl -K -". Tokens and passwords must
# not be on a command line, which every local user can read.
curl_line() {
    local value="${2//\\/\\\\}"
    printf '%s = "%s"\n' "$1" "${value//\"/\\\"}"
}

# locate_3xui_api - sets XUI_URL from the panel's own settings
locate_3xui_api() {
    local port path listen env_port pid scheme="http" i code=""
    if [[ "${XUI_CMD[0]}" == docker ]]; then
        pid=$(docker inspect -f '{{.State.Pid}}' "${XUI_CMD[3]}" 2>/dev/null)
    else
        if ! unit_active x-ui; then
            print_info "Starting 3x-ui..."
            systemctl start x-ui 2>/dev/null
        fi
        pid=$(systemctl show -p MainPID --value x-ui 2>/dev/null)
    fi
    port=$(xui_setting -show port)
    # XUI_PORT in the environment of the panel wins over its settings
    env_port=$(tr '\0' '\n' 2>/dev/null <"/proc/${pid:-0}/environ" | sed -n 's/^XUI_PORT=//p')
    [[ "$env_port" =~ ^[0-9]+$ ]] && port="$env_port"
    path=$(xui_setting -show webBasePath)
    path="${path#/}"
    path="${path%/}"
    listen=$(xui_setting -getListen listenIP)
    case "$listen" in
        "" | 0.0.0.0 | ::) listen="127.0.0.1" ;;
        *:*) listen="[${listen}]" ;;
    esac
    [[ "$port" =~ ^[0-9]+$ ]] || {
        print_fail "Could not read the port of the 3x-ui panel"
        return 1
    }
    [[ -n "$(xui_setting -getCert cert)" ]] && scheme="https"
    XUI_URL="${scheme}://${listen}:${port}${path:+/${path}}"
    XUI_HOST=""
    for ((i = 0; i < 20; i++)); do
        code=$(curl -gksS --max-time 5 -o /dev/null -w '%{http_code}' "${XUI_URL}/" 2>/dev/null) && break
        code=""
        sleep 1
    done
    if [[ -z "$code" ]]; then
        print_fail "The 3x-ui panel does not answer on ${listen}:${port}. Check: systemctl status x-ui"
        return 1
    fi
    while [[ "$code" == 403 ]]; do
        print_info "This panel only answers to its own domain (Listen Domain in the panel settings)."
        ask XUI_HOST "Domain of the panel (0 to cancel)"
        [[ "$XUI_HOST" == 0 ]] && return 1
        valid_domain "$XUI_HOST" || {
            print_fail "That is not a domain name."
            continue
        }
        code=$(curl -gksS --max-time 5 -o /dev/null -w '%{http_code}' -H "Host: ${XUI_HOST}" "${XUI_URL}/" 2>/dev/null)
    done
    return 0
}

# xui_curl <config lines> <path> - a request to the panel
xui_curl() {
    {
        [[ -z "$XUI_HOST" ]] || curl_line header "Host: ${XUI_HOST}"
        printf '%s\n' "$1"
    } | curl -gksS --max-time 25 -K - "${XUI_URL}$2" 2>/dev/null
}

# xui_api <method> <path> [json] - answer in XUI_BODY
xui_api() {
    local conf="$XUI_AUTH"
    conf+=$'\n'"$(curl_line request "$1")"
    if [[ -n "${3:-}" ]]; then
        conf+=$'\n'"$(curl_line header "Content-Type: application/json")"
        conf+=$'\n'"$(curl_line data "$3")"
    fi
    XUI_BODY=$(xui_curl "$conf" "$2")
    [[ "$(jq -r '.success' 2>/dev/null <<<"$XUI_BODY")" == true ]]
}

xui_csrf() { xui_curl "$(curl_line cookie-jar "$XUI_JAR")"$'\n'"$(curl_line cookie "$XUI_JAR")" /csrf-token | jq -r '.obj // empty' 2>/dev/null; }

# login_3xui - API token of the panel, or its login for older panels
login_3xui() {
    local token user pass code csrf conf
    # Only by name: without one, some versions replace a token that is in use
    token=$(xui setting -getApiToken -tokenName dnstm-setup | awk '/^apiToken:/ {print $2; exit}')
    if [[ -n "$token" ]]; then
        XUI_AUTH=$(curl_line header "Authorization: Bearer ${token}")
        xui_api GET /panel/api/inbounds/list && return 0
    fi
    XUI_JAR=$(mktemp) || return 1 # deleted by cleanup_on_exit
    printf '\n'
    print_info "Log in to your 3x-ui panel to add the inbound."
    while true; do
        ask user "Panel username (0 to cancel)" "admin"
        [[ "$user" == 0 ]] && return 1
        ask_hidden pass "Panel password"
        ask code "Two-factor code (leave blank if it is off)"
        : >"$XUI_JAR"
        csrf=$(xui_csrf)
        conf="$(curl_line cookie "$XUI_JAR")"$'\n'"$(curl_line cookie-jar "$XUI_JAR")"
        [[ -z "$csrf" ]] || conf+=$'\n'"$(curl_line header "X-CSRF-Token: ${csrf}")"
        conf+=$'\n'"$(curl_line data-urlencode "username=${user}")"
        conf+=$'\n'"$(curl_line data-urlencode "password=${pass}")"
        [[ -z "$code" ]] || conf+=$'\n'"$(curl_line data-urlencode "twoFactorCode=${code}")"
        xui_curl "$conf" /login >/dev/null
        csrf=$(xui_csrf)
        XUI_AUTH=$(curl_line cookie "$XUI_JAR")
        [[ -z "$csrf" ]] || XUI_AUTH+=$'\n'"$(curl_line header "X-CSRF-Token: ${csrf}")"
        xui_api GET /panel/api/inbounds/list && return 0
        print_fail "The panel did not accept this login. Please try again."
    done
}

# install_3xui - new panel, reachable only from this server
install_3xui() {
    local user pass port path script log rc=0
    while true; do
        ask user "Panel admin username" "admin"
        [[ "$user" =~ ^[A-Za-z0-9._-]{1,32}$ ]] && break
        print_fail "Use only letters, digits, dot, dash and underscore."
    done
    while true; do
        ask pass "Panel admin password (leave blank to generate one)"
        [[ -n "$pass" ]] || pass=$(random_text 16)
        [[ ${#pass} -ge 8 && "$pass" =~ ^[[:graph:]]+$ ]] && break
        print_fail "Use at least 8 characters, no spaces."
    done
    ask_free_port port "Panel web port" "$(free_port 2053)" 1
    path=$(random_text 12)
    script=$(mktemp) || return 1
    print_info "Installing 3x-ui (can take a few minutes)..."
    if ! fetch "$XUI_INSTALL_URL" "$script"; then
        rm -f "${script:?}"
        print_fail "Could not download the 3x-ui installer. Check the network and try again."
        return 1
    fi
    log=$(XUI_NONINTERACTIVE=1 XUI_USERNAME="$user" XUI_PASSWORD="$pass" XUI_PANEL_PORT="$port" \
        XUI_WEB_BASE_PATH="$path" XUI_SSL_MODE=none DEBIAN_FRONTEND=noninteractive \
        timeout --kill-after=10 900 bash "$script" </dev/null 2>&1) || rc=$?
    rm -f "${script:?}"
    if ((rc != 0)) || ! find_3xui; then
        print_fail "The 3x-ui installer failed:"
        show_tail "$log" 10
        return 1
    fi
    xui setting -listenIP 127.0.0.1 >/dev/null
    systemctl restart x-ui 2>/dev/null
    locate_3xui_api || return 1
    port=$(xui_setting -show port)
    path=$(xui_setting -show webBasePath)
    path="${path#/}"
    print_ok "3x-ui is installed"
    printf '\n'
    print_section "Panel Access"
    printf '  Username:  %s%s%s\n' "$GREEN" "$user" "$NC"
    printf '  Password:  %s%s%s\n' "$GREEN" "$pass" "$NC"
    printf '\n  The panel only answers on this server, because it has no HTTPS certificate.\n'
    printf '  To open it, run this on your own computer and keep it running:\n'
    printf '    %sssh -L %s:127.0.0.1:%s root@%s%s\n' "$GREEN" "$port" "$port" "${SERVER_IP:-your-server}" "$NC"
    printf '  Then open:  %shttp://127.0.0.1:%s/%s%s\n\n' "$GREEN" "$port" "$path" "$NC"
}

# add_3xui_inbound - creates XRAY_PROTOCOL on 127.0.0.1:XRAY_PORT in the panel
add_3xui_inbound() {
    local settings payload i
    # The panel remembers the email of a deleted client, so it must be new
    settings=$(CRED="$XRAY_CREDENTIAL" jq -nc --arg p "$XRAY_PROTOCOL" \
        --arg e "dnstt-${XRAY_PORT}-$(random_text 6)" --arg s "$(random_text 16)" '
        {email: $e, subId: $s, enable: true} as $client
        | if $p == "vless" then {clients: [$client + {id: env.CRED, flow: ""}], decryption: "none", fallbacks: []}
          elif $p == "vmess" then {clients: [$client + {id: env.CRED, security: "auto"}]}
          elif $p == "trojan" then {clients: [$client + {password: env.CRED}], fallbacks: []}
          else {method: "chacha20-ietf-poly1305", password: env.CRED, network: "tcp,udp"} end')
    payload=$(SETTINGS="$settings" jq -nc --argjson port "$XRAY_PORT" --arg p "$XRAY_PROTOCOL" '{
        remark: ("DNSTT-" + $p), enable: true, listen: "127.0.0.1", port: $port, protocol: $p,
        expiryTime: 0, total: 0, settings: env.SETTINGS,
        streamSettings: "{\"network\":\"tcp\",\"security\":\"none\",\"tcpSettings\":{\"header\":{\"type\":\"none\"}}}",
        sniffing: "{}"}')
    if ! xui_api POST /panel/api/inbounds/add "$payload"; then
        print_fail "3x-ui did not accept the inbound: $(jq -r '.msg // "no usable answer"' 2>/dev/null <<<"$XUI_BODY")"
        return 1
    fi
    XUI_INBOUND=$(jq -r '.obj.id // empty' <<<"$XUI_BODY")
    for ((i = 0; i < 24; i++)); do
        if tcp_open "$XRAY_PORT"; then
            print_ok "Added ${XRAY_PROTOCOL} inbound on 127.0.0.1:${XRAY_PORT}"
            return 0
        fi
        ((i == 10)) && [[ "${XUI_CMD[0]}" != docker ]] && systemctl restart x-ui 2>/dev/null
        sleep 1
    done
    print_fail "3x-ui saved the inbound, but Xray does not listen on port ${XRAY_PORT}"
    remove_inbound
    print_info "Check the Xray status and logs in your panel."
    return 1
}

# ─── Headless Xray ─────────────────────────────────────────────────────────────

install_xray_headless() {
    local script log rc=0
    if [[ -x /usr/local/bin/xray ]] && unit_exists xray.service; then
        print_ok "Xray is already installed"
        return 0
    fi
    print_info "Installing Xray without a web panel..."
    script=$(mktemp) || return 1
    if ! fetch "$XRAY_INSTALL_URL" "$script"; then
        rm -f "${script:?}"
        print_fail "Could not download the Xray installer. Check the network and try again."
        return 1
    fi
    log=$(timeout --kill-after=10 600 bash "$script" install </dev/null 2>&1) || rc=$?
    rm -f "${script:?}"
    if ((rc != 0)) || [[ ! -x /usr/local/bin/xray ]] || ! unit_exists xray.service; then
        print_fail "The Xray installer failed:"
        show_tail "$log" 10
        return 1
    fi
    print_ok "Xray installed"
}

# write_xray_config <file> - puts it in place with an owner and a mode that let
# the Xray service read it
write_xray_config() {
    local group
    if [[ -s "$XRAY_HEADLESS_CONFIG" ]]; then
        cat "$1" >"$XRAY_HEADLESS_CONFIG"
        return
    fi
    mkdir -p "$(dirname "$XRAY_HEADLESS_CONFIG")"
    cat "$1" >"$XRAY_HEADLESS_CONFIG" || return 1
    group=$(systemctl show -p User --value xray.service 2>/dev/null)
    group=$(id -gn "${group:-root}" 2>/dev/null)
    chown "root:${group:-root}" "$XRAY_HEADLESS_CONFIG" && chmod 640 "$XRAY_HEADLESS_CONFIG"
}

add_headless_inbound() {
    local inbound work i ok=false
    inbound=$(CRED="$XRAY_CREDENTIAL" jq -nc --argjson port "$XRAY_PORT" --arg p "$XRAY_PROTOCOL" '
        (if $p == "vless" then {clients: [{id: env.CRED}], decryption: "none"}
         elif $p == "vmess" then {clients: [{id: env.CRED}]}
         elif $p == "trojan" then {clients: [{password: env.CRED}]}
         else {method: "chacha20-ietf-poly1305", password: env.CRED, network: "tcp,udp"} end) as $s
        | {listen: "127.0.0.1", port: $port, protocol: $p, settings: $s, tag: "dnstt-\($p)-\($port)"}
        + (if $p == "shadowsocks" then {} else {streamSettings: {network: "tcp", security: "none"}} end)')
    work=$(mktemp -d) || return 1
    if [[ -s "$XRAY_HEADLESS_CONFIG" ]]; then
        cat "$XRAY_HEADLESS_CONFIG" >"${work}/old.json"
    else
        echo '{}' >"${work}/old.json"
    fi
    if ! INBOUND="$inbound" jq '
            (env.INBOUND | fromjson) as $new
            | .log //= {loglevel: "warning"}
            | .inbounds = ((.inbounds // []) + [$new])
            | if ((.outbounds // []) | length) == 0 then .outbounds = [{protocol: "freedom", tag: "direct"}] else . end' \
        "${work}/old.json" >"${work}/new.json" 2>/dev/null; then
        rm -rf "${work:?}"
        print_fail "Could not read ${XRAY_HEADLESS_CONFIG} (is it valid JSON without comments?)"
        return 1
    fi
    if /usr/local/bin/xray run -test -c "${work}/new.json" >"${work}/log" 2>&1 && write_xray_config "${work}/new.json"; then
        systemctl enable xray >/dev/null 2>&1
        systemctl restart xray 2>/dev/null
        for ((i = 0; i < 10; i++)); do
            sleep 1
            tcp_open "$XRAY_PORT" && unit_active xray && ok=true && break
        done
        [[ "$ok" == true ]] || journalctl -u xray -n 8 --no-pager >"${work}/log" 2>&1
    fi
    if [[ "$ok" != true ]]; then
        print_fail "Xray does not work with the new inbound; keeping the old configuration:"
        show_tail "$(cat "${work}/log")"
        if ! cmp -s "${work}/old.json" "$XRAY_HEADLESS_CONFIG"; then
            cat "${work}/old.json" >"$XRAY_HEADLESS_CONFIG"
            systemctl restart xray 2>/dev/null
        fi
        rm -rf "${work:?}"
        return 1
    fi
    rm -rf "${work:?}"
    print_ok "Added ${XRAY_PROTOCOL} inbound on 127.0.0.1:${XRAY_PORT}"
}

# headless_config_ok - other settings files would not be read, or be mixed up
headless_config_ok() {
    [[ "$(systemctl show -p ExecStart --value xray.service 2>/dev/null)" =~ [[:space:]]-c(onfig)?[[:space:]=]${XRAY_HEADLESS_CONFIG//./\\.}([[:space:]]|$) ]] && return 0
    print_fail "The Xray service of this server does not use ${XRAY_HEADLESS_CONFIG}, so this script cannot add an inbound to it."
    return 1
}

# remove_inbound - undoes add_3xui_inbound or add_headless_inbound
remove_inbound() {
    local work done=false i
    if [[ "$XRAY_PANEL" == headless ]]; then
        work=$(mktemp) || return 1
        if jq --arg tag "dnstt-${XRAY_PROTOCOL}-${XRAY_PORT}" '.inbounds |= map(select(.tag != $tag))' \
            "$XRAY_HEADLESS_CONFIG" >"$work" 2>/dev/null && [[ -s "$work" ]]; then
            cat "$work" >"$XRAY_HEADLESS_CONFIG" && systemctl restart xray 2>/dev/null && done=true
        fi
        rm -f "${work:?}"
    elif [[ -n "$XUI_INBOUND" ]]; then
        # The panel can still be starting again
        for ((i = 0; i < 15; i++)); do
            xui_api POST "/panel/api/inbounds/del/${XUI_INBOUND}" && done=true && break
            [[ -z "$XUI_BODY" ]] || break
            sleep 1
        done
    fi
    if [[ "$done" == true ]]; then
        print_info "Removed the Xray inbound on port ${XRAY_PORT} again"
    else
        print_warn "The Xray inbound on port ${XRAY_PORT} is still there. Delete it in your panel or in ${XRAY_HEADLESS_CONFIG}."
    fi
}

# ─── --add-xray ────────────────────────────────────────────────────────────────

# free_port <first> - the first unused TCP port from there
free_port() {
    local p="$1"
    while port_in_use "$p"; do p=$((p + 1)); done
    printf '%s' "$p"
}

# ask_free_port <variable> <question> <default> <lowest>
ask_free_port() {
    local __p
    while true; do
        ask __p "$2" "$3"
        if [[ ! "$__p" =~ ^[0-9]{1,5}$ ]] || ((10#$__p < $4 || 10#$__p > 65535)); then
            print_fail "Enter a number from $4 to 65535."
        elif port_in_use "$((10#$__p))"; then
            print_fail "Port ${__p} is already in use."
        else
            break
        fi
    done
    printf -v "$1" '%s' "$((10#$__p))"
}

ask_xray_protocol() {
    local choice
    printf '\n  %sXray Protocol:%s\n' "$BOLD" "$NC"
    printf '  %s1)%s  VLESS        %s(lightweight, recommended)%s\n' "$BOLD" "$NC" "$DIM" "$NC"
    printf '  %s2)%s  Shadowsocks  %s(widely supported, simple)%s\n' "$BOLD" "$NC" "$DIM" "$NC"
    printf '  %s3)%s  VMess        %s(V2Ray protocol)%s\n' "$BOLD" "$NC" "$DIM" "$NC"
    printf '  %s4)%s  Trojan       %s(HTTPS-like)%s\n\n' "$BOLD" "$NC" "$DIM" "$NC"
    while true; do
        ask choice "Select protocol (1-4)" "1"
        case "$choice" in
            1) XRAY_PROTOCOL=vless ;;
            2) XRAY_PROTOCOL=shadowsocks ;;
            3) XRAY_PROTOCOL=vmess ;;
            4) XRAY_PROTOCOL=trojan ;;
            *)
                print_warn "Please enter a number from 1 to 4."
                continue
                ;;
        esac
        break
    done
    case "$XRAY_PROTOCOL" in
        vless | vmess) XRAY_CREDENTIAL=$(cat /proc/sys/kernel/random/uuid) ;;
        *) XRAY_CREDENTIAL=$(random_text 32) ;;
    esac
}

# choose_xray - sets XRAY_PANEL to 3x-ui or headless. Returns 1 if cancelled.
choose_xray() {
    local choice rc=0
    print_info "Looking for Xray on this server..."
    find_3xui || rc=$?
    ((rc != 2)) || return 1
    if ((rc == 0)); then
        print_ok "Found the 3x-ui panel"
        XRAY_PANEL="3x-ui"
        locate_3xui_api && login_3xui
        return
    fi
    if [[ -x /usr/local/bin/xray ]] && unit_exists xray.service; then
        print_ok "Found Xray without a panel"
        XRAY_PANEL="headless"
        headless_config_ok || return 1
        confirm "Add the inbound to its configuration (${XRAY_HEADLESS_CONFIG})?" "y"
        return
    fi
    printf '\n  %sXray is not installed. How would you like to set it up?%s\n' "$BOLD" "$NC"
    printf '  %s1)%s  Full panel (3x-ui)   %s— web dashboard, user management, traffic stats%s\n' "$BOLD" "$NC" "$DIM" "$NC"
    printf '  %s2)%s  Headless (Xray only) %s— no web panel, lightweight%s\n' "$BOLD" "$NC" "$DIM" "$NC"
    printf '  %s0)%s  Cancel\n\n' "$BOLD" "$NC"
    while true; do
        ask choice "Select (0-2)" "1"
        printf '\n'
        case "$choice" in
            1)
                XRAY_PANEL="3x-ui"
                install_3xui && login_3xui
                return
                ;;
            2)
                XRAY_PANEL="headless"
                install_xray_headless && headless_config_ok
                return
                ;;
            0) return 1 ;;
            *) print_warn "Please enter 0, 1 or 2." ;;
        esac
    done
}

do_add_xray() {
    local tag n sub domain default="" out rc=0 backend
    banner
    require_root --add-xray
    require_dnstm
    print_header "Xray Backend via DNS Tunnel"
    print_dim "Adds an Xray inbound that only this server can reach, and a DNSTT tunnel"
    print_dim "that leads to it."
    print_dim "Phone (SlipNet + NekoBox) → DNS tunnel → Xray inbound → Internet"
    printf '\n'
    for_tools || return 1
    load_tunnels_or_explain || return 1
    want_multi_mode || return 1
    need_server_ip
    printf '\n'
    if ((${#TAGS[@]} > 0)); then default="${T_DOMAIN[${TAGS[0]}]#*.}"; fi
    ask_domain "Domain for the Xray tunnel" "$default"
    sub="x" n=1
    while tag_for_domain "${sub}.${DOMAIN}" >/dev/null; do
        n=$((n + 1))
        sub="x${n}"
    done
    domain="${sub}.${DOMAIN}"
    n=1
    while tag_exists "xray${n}"; do n=$((n + 1)); done
    tag="xray${n}"
    print_ok "Tunnel ${tag} will use ${domain}"
    printf '\n'
    choose_xray || {
        print_info "No tunnel was added."
        return 1
    }
    ask_xray_protocol
    ask_free_port XRAY_PORT "Internal port for the inbound" "$(free_port 10001)" 1024
    printf '\n'
    if [[ "$XRAY_PANEL" == headless ]]; then
        add_headless_inbound || return 1
    else
        add_3xui_inbound || return 1
    fi

    backend="xray-${XRAY_PORT}"
    out=$(dn backend add --type custom --address "127.0.0.1:${XRAY_PORT}" --tag "$backend" 2>&1) || rc=$?
    [[ "$out" == *exist* ]] && rc=0
    if ((rc != 0)); then
        print_fail "Could not add the backend to dnstm:"
        show_tail "$out"
    elif create_tunnel xray "$backend" "$domain" "$tag"; then
        save_xray_conf "$tag" "$domain" || print_warn "Could not save the Xray settings for --status"
        finish_tunnels
        report_tunnels "$tag" || rc=1
        print_xray_help "$tag" "$domain" "$sub"
        return "$rc"
    fi
    dn backend remove -t "$backend" --force >/dev/null 2>&1
    remove_inbound
    return 1
}

# print_xray_help <tag> <domain> <subdomain>
print_xray_help() {
    printf '\n'
    print_section "Required DNS Record"
    printf '  Type: %sNS%s  |  Name: %s%s%s  |  Value: %sns.%s%s\n\n' "$GREEN" "$NC" "$GREEN" "$3" "$NC" "$GREEN" "${2#*.}" "$NC"
    print_public_keys "$1"
    print_section "Link for SlipNet"
    printf '  %s%s%s\n\n' "$GREEN" "$(tunnel_slipnet_url "$1")" "$NC"
    print_xray_client "${XRAY_CONF_DIR}/$1.conf"
    print_section "Client Setup (SlipNet + NekoBox)"
    cat <<EOF
  1. Import the SlipNet link into SlipNet
  2. In SlipNet's settings, turn on Proxy Only Mode, then connect
  3. Import the Xray link into NekoBox and connect
     It uses 127.0.0.1:${SLIPNET_RAW_PORT}, the tunnel port of SlipNet
     (always the proxy port of the SlipNet profile + 1)
  4. In NekoBox, exclude the SlipNet app from the VPN (per-app proxy)

  ${DIM}Show this again with: ${SELF_CMD} --status${NC}

EOF
}

# ─── --manage ──────────────────────────────────────────────────────────────────

# run_action <function> [arguments] - in a subshell, so that Ctrl+C or a fatal
# error only ends the action
run_action() {
    local rc=0
    printf '\n'
    (
        trap - INT
        trap cleanup_on_exit EXIT
        "$@"
    ) || rc=$?
    if ((rc == EXIT_REEXEC)); then
        trap - INT # an ignored signal would stay ignored in the new process
        exec bash "${SCRIPT_FILE:-$INSTALL_PATH}" --manage
    fi
    return 0
}

do_manage() {
    local choice line
    require_root --manage
    require_dnstm
    banner
    if load_tunnels && [[ -n "$(repair_reasons)" ]]; then
        print_warn "This server has settings that can break tunnels:"
        while IFS= read -r line; do printf '      - %s\n' "$line"; done < <(repair_reasons)
        if confirm "Repair them now? Affected services restart" "y"; then run_action do_harden; fi
    fi
    trap ':' INT
    while true; do
        print_header "Management Menu"
        cat <<EOF
  ${BOLD} 1)${NC}  Show status           ${DIM}(tunnels, credentials, share URLs)${NC}
  ${BOLD} 2)${NC}  Add tunnel            ${DIM}(pick transport & backend)${NC}
  ${BOLD} 3)${NC}  Remove tunnel         ${DIM}(pick one to remove)${NC}
  ${BOLD} 4)${NC}  Add backup domain     ${DIM}(new domain → 8 more tunnels)${NC}
  ${BOLD} 5)${NC}  Manage SSH users      ${DIM}(add, list, change, delete)${NC}
  ${BOLD} 6)${NC}  Configure SOCKS auth  ${DIM}(enable, disable, or change login)${NC}
  ${BOLD} 7)${NC}  Repair & harden       ${DIM}(service settings of all tunnels)${NC}
  ${BOLD} 8)${NC}  Xray backend          ${DIM}(connect 3x-ui or Xray via DNS tunnel)${NC}
  ${BOLD} 9)${NC}  Change tunnel MTU     ${DIM}(DNSTT, NoizDNS, VayDNS)${NC}
  ${BOLD}10)${NC}  Update                ${DIM}(this script and dnstm)${NC}
  ${BOLD}11)${NC}  Disk cleanup          ${DIM}(logs)${NC}
  ${BOLD}12)${NC}  Diagnose              ${DIM}(find out what does not work)${NC}
  ${BOLD}13)${NC}  Monitor               ${DIM}(memory, connections, messages)${NC}
  ${BOLD}14)${NC}  ${RED}Uninstall everything${NC}

  ${BOLD} 0)${NC}  Exit

EOF
        printf '  Select [0-14]: '
        read_answer choice
        case "$(trim "$choice")" in
            1) run_action do_status ;;
            2) run_action do_add_tunnel ;;
            3) run_action do_remove_tunnel "" ;;
            4) run_action do_add_domain "" ;;
            5) run_action do_manage_users ;;
            6) run_action do_configure_socks_auth ;;
            7) run_action do_harden ;;
            8) run_action do_add_xray ;;
            9) run_action do_change_mtu ;;
            10) run_action do_update ;;
            11) run_action do_cleanup ;;
            12) run_action do_diag ;;
            13) run_action do_monitor ;;
            14)
                run_action do_uninstall
                hash -r
                have dnstm || return 0
                ;;
            0 | q | Q)
                printf '\n'
                return 0
                ;;
            "") continue ;;
            *)
                print_warn "Please enter a number from 0 to 14."
                continue
                ;;
        esac
        press_enter "Press Enter to return to the menu..."
    done
}

# ─── Start ─────────────────────────────────────────────────────────────────────

# locate_script - SCRIPT_FILE is empty when the script was piped into bash
SCRIPT_FILE="" SELF_CMD="sudo dnstm-setup"
locate_script() {
    local file
    file=$(readlink -f "${BASH_SOURCE[0]:-$0}" 2>/dev/null)
    if [[ -f "$file" && "$(sed -n 3p "$file" 2>/dev/null)" == "# dnstm-setup v"* ]]; then
        SCRIPT_FILE="$file"
        [[ "$file" == "$INSTALL_PATH" ]] || SELF_CMD="sudo bash $0"
    fi
}

usage_error() {
    printf 'Error: %s\nUse --help for usage information.\n' "$1" >&2
    exit 2
}

main() {
    local mode="" arg="" next
    locate_script
    while (($# > 0)); do
        next=""
        case "$1" in
            -h | --help) next=help ;;
            --about | --version | --status | --monitor | --diag | --manage | --uninstall | --add-tunnel | \
                --add-xray | --users | --harden | --cleanup | --update) next="${1#--}" ;;
            --remove-tunnel | --add-domain)
                next="${1#--}"
                if [[ -n "${2:-}" && "$2" != -* ]]; then
                    arg="$2"
                    shift
                fi
                ;;
            --mtu)
                DNSTT_MTU=$(parse_mtu "${2:-}") || usage_error "--mtu needs a value between 512 and 1400"
                shift
                ;;
            *) usage_error "Unknown option: $1" ;;
        esac
        if [[ -n "$next" ]]; then
            [[ -z "$mode" || "$mode" == "$next" ]] || usage_error "--${mode} and --${next} cannot be combined"
            mode="$next"
        fi
        shift
    done
    case "$mode" in
        "") do_setup ;;
        help) show_help ;;
        about) show_about ;;
        version) printf 'dnstm-setup v%s\n' "$VERSION" ;;
        status) do_status ;;
        monitor) do_monitor ;;
        diag) do_diag ;;
        manage) do_manage ;;
        uninstall) do_uninstall ;;
        add-tunnel) do_add_tunnel ;;
        remove-tunnel) do_remove_tunnel "$arg" ;;
        add-domain) do_add_domain "$arg" ;;
        add-xray) do_add_xray ;;
        users) do_manage_users ;;
        harden) do_harden ;;
        cleanup) do_cleanup ;;
        update)
            (do_update)
            local rc=$?
            if ((rc == EXIT_REEXEC)); then exec bash "${SCRIPT_FILE:-$INSTALL_PATH}" --update; fi
            return "$rc"
            ;;
    esac
}

# Everything above is only definitions, so a script that was cut off while it
# was downloaded does nothing.
main "$@"
exit $?
# end of dnstm-setup
