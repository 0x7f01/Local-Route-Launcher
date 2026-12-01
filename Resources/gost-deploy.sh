#!/bin/bash
# Runs on the explicitly selected Linux VPS. Protocol stdout uses the LRL: prefix.
set -Eeuo pipefail
export PATH=/usr/sbin:/usr/bin:/sbin:/bin:/usr/local/sbin:/usr/local/bin
umask 077

state=/var/lib/local-route-launcher-gost
unit=local-route-gost
service=$unit.service
renew=$unit-renew
unit_dir=/etc/systemd/system
account=local-route-gost
table=local_route_gost
config=$state/current
pending=$state/pending
version=3.3.3
checksums_digest=a702a17e5fad408cea238db930f2973ca5ffb34bda982425aeb924ae4e12433a
operation=${1:-}
token=${2:-}
step=unexpected

emit() { printf 'LRL:%s\n' "$1"; }
fail() { emit "error:$1"; exit 1; }
service_inactive() {
    local status=0
    systemctl is-active --quiet "$service" || status=$?
    [[ $status == 3 || $status == 4 ]]
}
trap 'emit "error:$step"' ERR
[[ $(id -u) == 0 ]] || fail permission
[[ $operation =~ ^(preflight|deploy|status|access|update|commit|rollback|start|stop|restart|uninstall)$ ]] || fail operation
[[ $(uname -s) == Linux && -d /run/systemd/system ]] || fail system
. /etc/os-release
[[ ${ID:-} == ubuntu && ${VERSION_ID:-} == 24.04 ]] || fail system
case $(uname -m) in
    x86_64) arch=amd64 ;;
    aarch64) arch=arm64 ;;
    *) fail architecture ;;
esac

configured_memory_kib() {
    local dmi_table=/sys/firmware/dmi/tables/DMI
    [[ -r $dmi_table ]] || return 0
    # SMBIOS Type 16 identifies system memory arrays. Type 17 reports the configured devices.
    od -An -v -tu1 -N 1048576 "$dmi_table" 2>/dev/null | awk '
        function little_endian(at, size,   value, i) {
            for (i = size - 1; i >= 0; i--) value = value * 256 + bytes[at + i]
            return value
        }
        { for (i = 1; i <= NF; i++) bytes[count++] = $i }
        END {
            offset = 0
            while (offset + 4 <= count) {
                type = bytes[offset]; record_size = bytes[offset + 1]
                if (record_size < 4 || offset + record_size > count) exit
                if (type == 127) { complete = 1; break }
                if (type == 16 && record_size >= 6) {
                    usage[little_endian(offset + 2, 2)] = bytes[offset + 5]
                    arrays++
                }
                if (type == 17) devices[device_count++] = offset
                separator = offset + record_size
                while (separator + 1 < count && (bytes[separator] || bytes[separator + 1])) separator++
                if (separator + 1 >= count) exit
                offset = separator + 2
            }
            if (!complete && offset != count) exit
            for (device = 0; device < device_count; device++) {
                at = devices[device]; record_size = bytes[at + 1]
                if (record_size < 14) exit
                array = little_endian(at + 4, 2)
                if (arrays && !(array in usage)) exit
                if (arrays && usage[array] != 3) continue
                size = little_endian(at + 12, 2)
                if (size == 65535 || size == 32768) exit
                if (size == 32767) {
                    if (record_size < 32) exit
                    extended = little_endian(at + 28, 4)
                    if (extended < 32767 || extended >= 2147483648) exit
                    total += extended * 1024
                } else if (size > 32768) total += size - 32768
                else total += size * 1024
            }
            if (total > 0) printf "%.0f\n", total
        }'
}

report_machine() {
    local cpus memory configured
    cpus=$(getconf _NPROCESSORS_ONLN 2>/dev/null || true)
    memory=$(awk '$1 == "MemTotal:" && $3 == "kB" {print $2; exit}' /proc/meminfo 2>/dev/null || true)
    configured=$(configured_memory_kib || true)
    [[ $cpus =~ ^[1-9][0-9]*$ ]] || cpus=
    [[ $memory =~ ^[1-9][0-9]*$ ]] || memory=
    [[ $configured =~ ^[1-9][0-9]*$ ]] || configured=
    emit "machine:$arch:$cpus:$memory:$configured"
}

if [[ $operation == preflight ]]; then
    emit "system:Ubuntu 24.04 · $arch"
    report_machine
    if [[ -f $state/owner ]]; then emit managed; fi
    exit 0
fi

[[ $operation == status || $token =~ ^[a-f0-9]{32}$ ]] || fail operation
[[ ! -L $state ]] || fail ownership
if [[ ! -f $state/owner ]]; then
    if [[ $operation == uninstall && ! -e $state && ! -e $unit_dir/$service && ! -e $unit_dir/$renew.service && ! -e $unit_dir/$renew.timer ]]; then
        # An SSH disconnect can hide a successful removal. A retry can confirm its result.
        service_inactive || fail ownership
        emit removed
        exit 0
    fi
    [[ $operation == deploy ]] || fail absent
    [[ ! -e $state && ! -e $unit_dir/$service && ! -e $unit_dir/$renew.service &&
        ! -e $unit_dir/$renew.timer ]] || fail ownership
    ! getent passwd "$account" >/dev/null || fail ownership
    ! getent group "$account" >/dev/null || fail ownership
    install -d -m 0755 "$state"
    printf 'Local Route Launcher\n' > "$state/owner"
fi
[[ $(cat "$state/owner") == 'Local Route Launcher' ]] || fail ownership
step=lock
exec 9>"$state/lock"
flock -n 9 || fail busy

cancel_timer() {
    systemctl stop "$unit-rollback-$1.timer" >/dev/null 2>&1 || true
}

clean_service() {
    for owned in "$service" "$renew.service" "$renew.timer"; do
        if [[ -e $unit_dir/$owned ]] && ! grep -Fxq '# local-route-launcher-gost managed' "$unit_dir/$owned"; then
            fail ownership
        fi
    done
    systemctl disable --now "$renew.timer" >/dev/null 2>&1 || true
    systemctl stop "$renew.service" >/dev/null 2>&1 || true
    systemctl disable --now "$service" >/dev/null 2>&1 || true
    service_inactive || fail service
    if [[ -f $state/firewall-owned ]] && nft list table inet "$table" >/dev/null 2>&1; then
        nft delete table inet "$table"
    fi
    rm -f -- "$unit_dir/$service" "$unit_dir/$renew.service" "$unit_dir/$renew.timer"
    systemctl daemon-reload
    if [[ -f $state/user-created ]]; then
        if getent passwd "$account" >/dev/null; then userdel "$account"; fi
        if getent group "$account" >/dev/null; then groupdel "$account"; fi
    fi
    rm -rf -- "$state"
}

restore() {
    [[ -f $pending/token && $(cat "$pending/token") == "$1" ]] || fail transaction
    if [[ -d $pending/previous ]]; then
        systemctl stop "$service" >/dev/null 2>&1 || true
        service_inactive || fail service
        rm -rf -- "$config"
        cp -a -- "$pending/previous" "$config"
        if [[ -f $pending/running ]]; then systemctl start "$service"; fi
        rm -rf -- "$pending"
    else
        clean_service
    fi
    cancel_timer "$1"
}

report() {
    if [[ -f $pending/token ]]; then emit pending; fi
    if systemctl is-active --quiet "$service"; then emit running
    elif service_inactive; then emit stopped
    else emit service-unknown; fi
    if [[ -x $config/gost && -f $config/version ]]; then emit "version:$(cat "$config/version")"; fi
    report_machine
}

if [[ $operation == status ]]; then report; exit 0; fi
if [[ $operation == rollback || $operation == commit ]]; then
    if [[ ! -f $pending/token && -f $state/committed && $(cat "$state/committed") == "$token" ]]; then
        [[ $operation == commit ]] || fail committed
        report
        exit 0
    fi
    [[ -f $pending/token && $(cat "$pending/token") == "$token" ]] || fail transaction
    step=finalize
    if [[ $operation == rollback ]]; then restore "$token"; emit rolled-back
    else
        systemctl is-active --quiet "$service" || fail service
        if [[ ! -d $pending/previous ]]; then systemctl enable "$service" >/dev/null; systemctl enable --now "$renew.timer" >/dev/null; fi
        if [[ -f $pending/restore-stopped ]]; then
            systemctl stop "$service"
            service_inactive || fail service
        fi
        printf '%s\n' "$token" > "$state/committed"
        rm -rf -- "$pending"
        cancel_timer "$token"
        emit committed
        report
    fi
    exit 0
fi
[[ ! -e $pending ]] || fail busy

case $operation in
    start|stop|restart)
        [[ -f $config/version ]] || fail absent
        step=service
        systemctl "$operation" "$service"
        report
        exit 0 ;;
    uninstall)
        step=uninstall
        clean_service
        emit removed
        exit 0 ;;
esac

identity=${3:-}
port=${4:-}
allow=${5:-}
socks=${6:-0}
kind=${7:-}
expected_version=${8:-}
valid_port() { [[ $1 =~ ^[1-9][0-9]{0,4}$ ]] && (( $1 <= 65535 )); }
[[ $identity =~ ^[a-zA-Z0-9:][a-zA-Z0-9.:-]{0,252}$ ]] || fail configuration
[[ $kind == ip || $kind == domain ]] || fail configuration
[[ $allow =~ ^[0-9a-fA-F:.]+(/[1-9][0-9]{0,2})?$ ]] || fail configuration
valid_port "$port" || fail configuration
[[ $port != 80 ]] || fail port
if [[ $socks != 0 ]]; then
    valid_port "$socks" && [[ $socks != "$port" && $socks != 80 ]] || fail port
fi

if [[ $operation == deploy ]]; then
    [[ ! -e $config ]] || fail managed
    for listen in "$port" "$socks" 80; do
        if [[ $listen != 0 && -n $(ss -Hlt "( sport = :$listen )") ]]; then fail port; fi
    done
    if command -v nft >/dev/null && nft list table inet "$table" >/dev/null 2>&1; then fail ownership; fi
else
    [[ -f $config/version && -f $state/settings ]] || fail absent
    settings=()
    while IFS= read -r line; do settings+=("$line"); done < "$state/settings"
    [[ ${#settings[@]} == 4 ]] || fail configuration
    [[ $identity == "${settings[0]}" && $port == "${settings[1]}" &&
        $socks == "${settings[2]}" && $kind == "${settings[3]}" ]] || fail configuration
    if [[ $operation == update ]]; then
        [[ -z $expected_version || $expected_version == "$version" ]] || fail version-changed
        installed=$(cat "$config/version")
        [[ $installed =~ ^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$ ]] || fail version-unreadable
        if [[ $installed == "$version" ]]; then
            emit up-to-date
            report
            exit 0
        fi
        [[ $(printf '%s\n' "$installed" "$version" | LC_ALL=C sort -V | head -n 1) == "$installed" ]] || fail version-changed
    fi
fi

step=transaction
install -d -m 0700 "$pending"
printf '%s\n' "$token" > "$pending/token"
if [[ -d $config ]]; then
    cp -a -- "$config" "$pending/previous"
    if systemctl is-active --quiet "$service"; then touch "$pending/running"; fi
    if [[ $operation == update && ! -f $pending/running ]]; then touch "$pending/restore-stopped"; fi
fi
# Persist the exact audited script so the VPS can restore after a dropped SSH connection.
[[ -n ${BASH_EXECUTION_STRING:-} ]] || fail transaction
printf '%s\n' "$BASH_EXECUTION_STRING" > "$state/rollback.sh"
chmod 0700 "$state/rollback.sh"
on_error() {
    local code=$?
    trap - EXIT
    if (( code != 0 )) && [[ -f $pending/token ]]; then
        flock -u 9
        if /bin/bash "$state/rollback.sh" rollback "$token"; then :; else emit recovery-required; fi
    fi
    exit "$code"
}
trap on_error EXIT
systemd-run --quiet --unit="$unit-rollback-$token" --on-active=15min \
    /bin/bash "$state/rollback.sh" rollback "$token"

install -d -m 0755 "$config"
if [[ $operation == deploy || $operation == update ]]; then
    step=packages
    packages=()
    command -v nft >/dev/null || packages+=(nftables)
    command -v curl >/dev/null || packages+=(curl ca-certificates)
    if [[ $operation == deploy && ! -x /snap/bin/certbot ]] && ! command -v snap >/dev/null; then
        if ! command -v certbot >/dev/null || { [[ $kind == ip ]] && ! certbot --help all 2>/dev/null | grep -F -- '--ip-address' >/dev/null; }; then
            packages+=(snapd)
        fi
    fi
    if (( ${#packages[@]} )); then
        apt-get -q update >/dev/null
        DEBIAN_FRONTEND=noninteractive apt-get -qy install "${packages[@]}" >/dev/null
    fi
    step=download
    emit downloading
    archive=gost_${version}_linux_${arch}.tar.gz
    release=https://github.com/go-gost/gost/releases/download/v$version
    curl --disable -fsSL --proto '=https' --proto-redir '=https' --max-time 120 -o "$pending/checksums.txt" "$release/checksums.txt"
    printf '%s  %s\n' "$checksums_digest" "$pending/checksums.txt" | sha256sum -c --status
    curl --disable -fsSL --proto '=https' --proto-redir '=https' --max-time 180 -o "$pending/$archive" "$release/$archive"
    awk -v archive="$archive" '$2==archive { print $1 "  " $2; found++ } END { if(found!=1) exit 1 }' "$pending/checksums.txt" |
        (cd "$pending" && sha256sum -c --status --strict)
    tar -xOzf "$pending/$archive" gost > "$pending/gost"
    install -m 0755 "$pending/gost" "$config/gost.new"
    mv -f -- "$config/gost.new" "$config/gost"
    printf '%s\n' "$version" > "$config/version"
fi

if [[ $operation == deploy ]]; then
    step=certificate
    emit certifying
    certbot=$(command -v certbot || true)
    if [[ ! -x /snap/bin/certbot ]] && { [[ -z $certbot ]] ||
        { [[ $kind == ip ]] && ! "$certbot" --help all 2>/dev/null | grep -F -- '--ip-address' >/dev/null; }; }; then
        snap install --classic certbot >/dev/null
    fi
    if [[ -x /snap/bin/certbot ]]; then certbot=/snap/bin/certbot; fi
    [[ -n $certbot ]] || fail certificate
    certargs=(--domains "$identity")
    if [[ $kind == ip ]]; then certargs=(--preferred-profile shortlived --ip-address "$identity"); fi
    "$certbot" certonly --standalone --preferred-challenges http --non-interactive --agree-tos \
        --register-unsafely-without-email --cert-name proxy "${certargs[@]}" \
        --config-dir "$state/acme" --work-dir "$state/acme-work" --logs-dir "$state/acme-logs"
    printf '%s\n' "$identity" "$port" "$socks" "$kind" > "$state/settings"
    step=service
    touch "$state/firewall-owned"
    useradd --system --user-group --no-create-home --shell /usr/sbin/nologin "$account"
    touch "$state/user-created"
    # Web service egress and allowed-source enforcement both use this dedicated nft table.
    cat > "$state/firewall" <<FIREWALL
#!/bin/bash
set -eu
case "\$1" in
  apply) exec nft -f "$config/rules.nft" ;;
  remove)
    if nft list table inet "$table" >/dev/null 2>&1; then nft delete table inet "$table"; fi ;;
esac
FIREWALL
    chmod 0700 "$state/firewall"
    cat > "$unit_dir/$service" <<SERVICE
# local-route-launcher-gost managed
[Unit]
Description=Local Route Launcher GOST
Wants=network-online.target
After=network-online.target
[Service]
User=$account
Group=$account
ExecStartPre=+$state/firewall apply
ExecStart=$config/gost -C /run/credentials/$service/proxy.yml
ExecStopPost=+$state/firewall remove
LoadCredential=proxy.yml:$config/proxy.yml
LoadCredential=cert.pem:$state/acme/live/proxy/fullchain.pem
LoadCredential=key.pem:$state/acme/live/proxy/privkey.pem
AmbientCapabilities=CAP_NET_BIND_SERVICE
CapabilityBoundingSet=CAP_NET_BIND_SERVICE
NoNewPrivileges=yes
ProtectSystem=strict
ProtectHome=yes
PrivateTmp=yes
RestrictAddressFamilies=AF_INET AF_INET6 AF_UNIX
Restart=on-failure
RestartSec=3
[Install]
WantedBy=multi-user.target
SERVICE
    cat > "$unit_dir/$renew.service" <<RENEW
# local-route-launcher-gost managed
[Unit]
Description=Renew Local Route Launcher proxy certificate
After=network-online.target
[Service]
Type=oneshot
ExecStart=/usr/bin/flock $state/lock $certbot renew --non-interactive --config-dir $state/acme --work-dir $state/acme-work --logs-dir $state/acme-logs --deploy-hook "/usr/bin/systemctl try-restart $service"
RENEW
    cat > "$unit_dir/$renew.timer" <<TIMER
# local-route-launcher-gost managed
[Unit]
Description=Check the Local Route Launcher proxy certificate
[Timer]
OnCalendar=*-*-* 03,15:00:00
RandomizedDelaySec=30m
Persistent=true
[Install]
WantedBy=timers.target
TIMER
    systemctl daemon-reload
fi

step=firewall
family=ip
[[ $allow != *:* ]] || family=ip6
ports=$port
[[ $socks == 0 ]] || ports="$port, $socks"
uid=$(id -u "$account")
cat > "$config/rules.nft" <<RULES
add table inet $table
flush table inet $table
table inet $table {
    chain proxy_input {
        type filter hook input priority -5; policy accept;
        tcp dport { $ports } $family saddr $allow accept
        tcp dport { $ports } drop
    }
    chain proxy_output {
        type filter hook output priority -5; policy accept;
        meta skuid $uid ct state new ip daddr { 0.0.0.0/8, 10.0.0.0/8, 100.64.0.0/10, 127.0.0.0/8, 169.254.0.0/16, 172.16.0.0/12, 192.0.0.0/24, 192.168.0.0/16, 198.18.0.0/15, 224.0.0.0/3 } reject
        meta skuid $uid ct state new ip6 daddr { ::/96, ::ffff:0:0/96, fc00::/7, fe80::/10, ff00::/8 } reject
        meta skuid $uid ct state new fib daddr type local reject
    }
}
RULES
nft -c -f "$config/rules.nft"
step=configure
cat > "$config/proxy.yml" <<YAML
services:
- name: https
  addr: ":$port"
  admission: clients
  resolver: public-dns
  handler:
    type: http
  listener:
    type: tls
    tls:
      certFile: /run/credentials/$service/cert.pem
      keyFile: /run/credentials/$service/key.pem
YAML
if [[ $socks != 0 ]]; then
    cat >> "$config/proxy.yml" <<YAML
- name: socks
  addr: ":$socks"
  admission: clients
  resolver: public-dns
  handler:
    type: socks5
    metadata:
      notls: true
      udp: false
      bind: false
  listener:
    type: tcp
YAML
fi
cat >> "$config/proxy.yml" <<YAML
admissions:
- name: clients
  whitelist: true
  matchers:
  - "$allow"
resolvers:
- name: public-dns
  nameservers:
  - addr: 1.1.1.1
  - addr: 9.9.9.9
YAML

step=service
emit starting
systemctl restart "$service"
systemctl is-active --quiet "$service"
emit verify
report
