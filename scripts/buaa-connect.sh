#!/bin/bash
# 读取认证配置（学号、密码）
CONF="/etc/buaa-auth.conf"
if [ ! -f "$CONF" ]; then
    echo "ERROR: 缺少配置文件 $CONF，请参考 buaa-auth.conf.example 创建"
    exit 1
fi
source "$CONF"

IFACE="apcli0"
AP_IFACE="ra0"
MAX_RETRY=5
TAG="BUAA"

log() {
    echo "$1" | logger -t "$TAG"
    echo "[$(date '+%H:%M:%S')] $1"
}

is_associated() {
    rssi=$(iwpriv $IFACE stat 2>/dev/null | grep "Rssi:" | awk '{print $2}')
    [ -n "$rssi" ] && [ "$rssi" != "0" ]
}

connect_wifi() {
    log "连接 BUAA-WiFi..."
    ifconfig $AP_IFACE up 2>/dev/null
    ifconfig $IFACE up 2>/dev/null
    iwpriv $IFACE set ApCliSsid="BUAA-WiFi"
    iwpriv $IFACE set ApCliAuthMode=OPEN
    iwpriv $IFACE set ApCliEncrypType=NONE
    iwpriv $IFACE set ApCliEnable=1

    local i=0
    while [ $i -lt 15 ]; do
        is_associated && return 0
        sleep 2
        i=$((i+2))
    done
    return 1
}

get_ip() {
    log "获取 IP..."
    ifup wwan 2>/dev/null
    sleep 5
    ip=$(ifconfig $IFACE 2>/dev/null | grep "inet addr" | awk -F: '{print $2}' | awk '{print $1}')
    [ -n "$ip" ] && log "IP: $ip" && return 0
    return 1
}

is_portal_online() {
    result=$(curl -k -s --noproxy '*' "https://gw.buaa.edu.cn/cgi-bin/rad_user_info" 2>/dev/null)
    ! echo "$result" | grep -q "not_online_error"
}

main() {
    log "=== BUAA 连接脚本启动 ==="
    for attempt in $(seq 1 $MAX_RETRY); do
        log "--- 第 $attempt/$MAX_RETRY 次 ---"

        if ! is_associated 2>/dev/null; then
            connect_wifi || { log "WiFi 关联失败"; sleep 5; continue; }
        fi
        log "WiFi 已关联"

        if ! ifconfig $IFACE 2>/dev/null | grep -q "inet addr"; then
            get_ip || { log "获取 IP 失败"; sleep 3; continue; }
        fi
        log "IP 已就绪"

        if is_portal_online; then
            log "Portal 已在线"
        else
            log "Portal 认证..."
            result=$(bash /usr/sbin/buaa-login.sh -u $USERNAME -p $PASSWORD)
            log "$result"
            echo "$result" | grep -qE '"res":"ok"|ip_already_online' || { log "认证失败，重试"; sleep 3; continue; }
        fi

        if ping -c 1 -W 3 223.5.5.5 > /dev/null 2>&1; then
            log "=== 连接成功 ==="
            return 0
        fi
        log "网络验证失败，重试..."
        sleep 3
    done
    log "=== 所有重试失败 ==="
    return 1
}
main
