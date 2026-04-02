# ImmortalWrt × 锐捷天蝎 X60 Pro （MT7986A） × BUAA-WiFi 自动认证

> 适用于 OpenWrt/ImmortalWrt 路由器，无线中继 BUAA-WiFi 并完成 Portal 自动认证。  
> 包含锐捷天蝎 X60 Pro 完整刷机记录。

---

## 功能

- 开机自动连接 BUAA-WiFi（无线中继 / AP+Client 模式）
- 自动完成深澜（Srun）Portal 认证（完整 xTEA + SHA1 + HMAC-MD5 协议）
- cron 每分钟 HTTP 检测，断线自动重连
- 日志写入系统日志，`logread -e BUAA` 查看

## 硬件

| 项目 | 参数 |
|------|------|
| 设备 | 锐捷天蝎 X60 Pro |
| 芯片 | MediaTek MT7986A |
| 固件 | ImmortalWrt 24.10 |
| 无线驱动 | mtwifi（MediaTek 闭源私有驱动） |

## 快速部署

### 1. 安装依赖

```bash
opkg update && opkg install bash
```

### 2. 上传脚本

```bash
scp -O scripts/buaa-connect.sh scripts/buaa-watchdog.sh scripts/buaa-login.sh root@192.168.110.1:/usr/sbin/
scp -O scripts/rc.local root@192.168.110.1:/etc/rc.local
chmod +x /usr/sbin/buaa-connect.sh /usr/sbin/buaa-watchdog.sh /usr/sbin/buaa-login.sh
```

### 3. 创建认证配置文件

```bash
# 在路由器上执行
cp /dev/stdin /etc/buaa-auth.conf << 'EOF'
USERNAME="你的学号"
PASSWORD="你的密码"
EOF
```

> 参考 `scripts/buaa-auth.conf.example`

### 4. 配置 cron watchdog

在 LuCI → 系统 → 计划任务 添加：

```
* * * * * /usr/sbin/buaa-watchdog.sh
```

或命令行：

```bash
echo '* * * * * /usr/sbin/buaa-watchdog.sh' >> /etc/crontabs/root
/etc/init.d/cron enable && /etc/init.d/cron restart
```

### 5. 手动测试

```bash
bash /usr/sbin/buaa-connect.sh
logread -e BUAA
```

### 6. 重启验证

```bash
reboot
# 等待约 15 秒后查看日志
logread -e BUAA
```

## 脚本说明

| 脚本 | 路径 | 作用 |
|------|------|------|
| `buaa-connect.sh` | `/usr/sbin/` | 主流程：WiFi 关联 → DHCP → Portal 认证，含 5 次重试 |
| `buaa-watchdog.sh` | `/usr/sbin/` | HTTP 检测网络，异常触发重连（cron 每分钟执行） |
| `buaa-login.sh` | `/usr/sbin/` | Portal 认证核心：xTEA + SHA1 + HMAC-MD5 完整实现 |
| `rc.local` | `/etc/` | 开机等待接口就绪后执行 connect.sh |

## 文档

- [配置指南](docs/配置指南.md) — 从刷机到上网的完整教程，跟着做就行
- [踩坑记录](docs/%E9%94%90%E6%8D%B7%E5%A4%A9%E8%9D%8EX60Pro%E5%88%B7OpenWrt%E8%BF%9E%E6%8E%A5BUAA-WiFi%E5%AE%8C%E6%95%B4%E8%AE%B0%E5%BD%95.md) — 24 个坑的详细记录，包含 mtwifi 驱动限制、Srun 认证协议、nftables 等

## 注意事项

- **BUAA-Mobile（802.1X/PEAP）无法使用**：mtwifi 不支持 WPA2-Enterprise，只能连 BUAA-WiFi（Portal 认证）
- **AP 信道必须与 BUAA-WiFi 一致**：先扫描确认信道，再 `uci set wireless.MT7986_1_1.channel='9'`
- **认证配置文件**：`/etc/buaa-auth.conf` 存放学号密码，不进 git 仓库

## 参考

- [SincereXIA/buaa-auth](https://github.com/SincereXIA/buaa-auth) — xTEA 算法来源
- [hobeedzc/BUAALogin](https://github.com/hobeedzc/BUAALogin)
- [ImmortalWrt](https://github.com/immortalwrt/immortalwrt)
- [immortalwrt-mt798x](https://github.com/hanwckf/immortalwrt-mt798x)
