#!/bin/bash
# BUAA-WiFi 网络守护（由 cron 每分钟触发，替代后台死循环）
# crontab: * * * * * /usr/sbin/buaa-watchdog.sh

TAG="BUAA"
PIDFILE="/tmp/buaa-watchdog.pid"

# 防止多实例并发（上一次重连还没结束时 cron 又触发了新的）
if [ -f "$PIDFILE" ] && kill -0 "$(cat "$PIDFILE")" 2>/dev/null; then
    exit 0
fi
echo $$ > "$PIDFILE"
trap 'rm -f "$PIDFILE"' EXIT

# HTTP 检测（Portal 过期后 ping 仍通但 HTTP 被劫持，不能用 ping）
HTTP_CODE=$(curl -k -s -o /dev/null -w "%{http_code}" \
    --max-time 5 --noproxy '*' https://www.baidu.com 2>/dev/null)

if [ "$HTTP_CODE" = "200" ]; then
    logger -t "$TAG" "网络正常"
else
    logger -t "$TAG" "网络异常（HTTP $HTTP_CODE），触发重连"
    bash /usr/sbin/buaa-connect.sh
fi
