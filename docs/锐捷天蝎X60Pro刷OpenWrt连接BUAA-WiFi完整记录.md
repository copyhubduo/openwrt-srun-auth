# 锐捷天蝎 X60 Pro 刷 ImmortalWrt + 北航校园网认证 踩坑记录

> 时间：2026年3月  
> 设备：锐捷天蝎 X60 Pro（MT7986A 方案）  
> 目标：刷入 ImmortalWrt，中继 BUAA-WiFi 并完成 Portal 认证

如果你只想看怎么配置，直接去 [配置指南](配置指南.md)。这里记录的是折腾过程中踩过的所有坑。

---

## 硬件规格

| 项目 | 参数 |
|------|------|
| 芯片 | MediaTek MT7986A（发哥） |
| 内存 | 512MB RAM |
| 闪存 | 128MB NOR Flash |
| 网口 | 1×2.5G WAN + 3×GE LAN |
| Wi-Fi | MT7986A 内置（2.4G + 5G） |
| 无线驱动 | mtwifi（MediaTek 闭源驱动） |

---

## 一、解锁 SSH

1. 登录路由器管理后台（默认 `192.168.110.1`）
2. 进入系统管理 → 系统升级 → 本地升级
3. 连续点击当前版本号 5~7 次，触发开发者模式
4. SSH 端口 54133，用锐捷工具箱获取用户名密码

```bash
ssh -p 54133 root@192.168.110.1
```

---

## 二、备份原厂分区

刷机前备份所有分区，刷坏了可以救砖。

### 查看分区表

```bash
cat /proc/mtd
```

输出示例：
```
dev:    size   erasesize  name
mtd0: 00100000 00020000 "bl2"
mtd1: 00200000 00020000 "u-boot-env"
mtd2: 00600000 00020000 "FIP"
mtd3: 00200000 00020000 "factory"
mtd4: 02000000 00020000 "ubi"
...
```

### 备份

**坑 1**：`mtd read` 不存在。OpenWrt 的 mtd 工具没有 read 子命令，用 `dd` 代替：

```bash
for i in 0 1 2 3 4 5 6 7; do
    dd if=/dev/mtd${i} of=/tmp/mtd${i}.bin
    echo "mtd${i} done"
done
```

### 传回电脑

**坑 2**：`scp` 报 `sftp-server not found`。路由器没有 sftp-server，加 `-O` 走 legacy SCP 协议（不依赖 sftp）：

```bash
mkdir -p ~/Desktop/锐捷刷机/backup
scp -O -P 54133 root@192.168.110.1:/tmp/mtd*.bin ~/Desktop/锐捷刷机/backup/
```

---

## 三、刷入 uboot

**坑 3**：一些教程漏掉了 `mtd erase FIP`，步骤是直接 `mtd write`。不先 erase 直接 write，数据不完整，可能变砖。参考 emtips.net 的官方教程，正确步骤必须先 erase。

### Step 1：上传 uboot

```bash
scp -O -P 54133 fip.bin root@192.168.110.1:/tmp/fip.bin
```

或者路由器直接下载（需要联网）：
```bash
curl -k -o /tmp/fip.bin https://mao.fan/shezhang/RuijieX60Pro/fip.bin
```

### Step 2：验证文件完整性

```bash
md5sum /tmp/fip.bin
# 对比官方提供的 MD5
```

### Step 3：刷入（注意顺序）

```bash
cd /tmp
mtd erase FIP
mtd write /tmp/fip.bin FIP
mtd verify /tmp/fip.bin FIP
mtd erase u-boot-env
```

`mtd verify` 输出 `Success` 才算刷入成功，否则重试。

---

## 四、刷入 ImmortalWrt

### 为什么用 ImmortalWrt 而不是原版 OpenWrt

- MT7986A 的无线驱动 mtwifi 是 MediaTek 闭源驱动
- 原版 OpenWrt 不包含 mtwifi，Wi-Fi 用不了
- ImmortalWrt 针对 MTK 方案做了适配，内置 mtwifi 支持
- 两者本质相同，ImmortalWrt 是基于 OpenWrt 的下游分支

### 固件下载

去 ImmortalWrt GitHub Releases 页面搜 `x60pro` 或 `mt7986`，选带 `squashfs-sysupgrade` 的长期支持版本。

**坑 4**：GitHub 默认显示最新版，可能是 Pre-release（预发行版）。往下翻找标着 Latest release 的稳定版。Pre-release 稳定性不如正式版，日常使用建议选稳定版。

### 进入 uboot Web 界面

1. 拔路由器电源
2. LAN 口接网线到电脑
3. 按住 RESET 键插电，等约 10 秒（紫灯闪烁后熄灭），松手
4. 电脑网卡设置静态 IP：
   - IP：`192.168.110.2`
   - 子网掩码：`255.255.255.0`
   - 网关：留空
5. 浏览器访问 `http://192.168.110.1`

**坑 10**：浏览器可能缓存了之前访问 `192.168.110.1` 时的 OpenWrt LuCI 页面，导致 uboot 的 Web 界面无法正常显示。用无痕模式打开即可绕过缓存。

### 刷入

1. 在 uboot 页面选择分区大小（选 107M）
2. 上传固件 `.bin` 文件
3. 点击更新，等 3~5 分钟
4. 路由器自动重启，访问 `192.168.110.1`，用户名 `root`，密码 `password`

---

## 五、ImmortalWrt 初始配置

### 访问后台

刷机完成后，用网线连接路由器 LAN 口，浏览器访问 `http://192.168.110.1`。

路由器本质上是一台跑 Linux 的小服务器，LAN 口和管理 IP（192.168.110.1）在一个网段，电脑插 LAN 口自动 DHCP 拿到 IP 就能访问后台。WAN 口朝外接互联网，不暴露管理页面。

### 修改软件源

ImmortalWrt 默认源在国内访问速度慢，改用国内镜像：

```bash
vi /etc/opkg/distfeeds.conf
```

将 `mirrors.vsean.net` 改为 `downloads.immortalwrt.org`，或使用中科大源等国内镜像。

---

## 六、连接 BUAA-WiFi

### BUAA 校园网认证方式

| 网络 | 认证方式 |
|------|---------|
| BUAA-WiFi | Portal 认证（Srun/深澜系统，HTTP 请求） |
| BUAA-Mobile | WPA2-Enterprise（802.1X PEAP） |
| 有线网 | Portal 认证（同 BUAA-WiFi） |

### 方案：无线中继（AP+Client 模式）

路由器作为无线客户端（apcli）连接 BUAA-WiFi，同时作为 AP 给自己的设备提供网络。

### mtwifi 的限制

**坑 5**：mtwifi 不支持 WPA2-Enterprise。尝试过以下方式连接 BUAA-Mobile（WPA2-Enterprise/PEAP），全部失败：

1. 通过 UCI 配置：
```bash
uci set wireless.wifinet1.encryption='wpa2'
uci set wireless.wifinet1.eap_type='peap'
# wifi reload 后 apcli0 无法关联
```

2. 手动写 `/etc/wpa_supplicant.conf`，启动 `wpa_supplicant -D nl80211`：
```
Failed to initialize driver 'nl80211'
```

mtwifi 是 MediaTek 闭源驱动，不走标准 mac80211/nl80211 接口，802.1X 在驱动层就不支持，没法绕过。所以只能连 BUAA-WiFi（Portal 认证），BUAA-Mobile 用不了。

### 无线配置：iwpriv 方式

mtwifi 使用 `iwpriv` 命令（MediaTek 私有 ioctl）配置无线，不使用标准的 `iw`。

**坑 6**：AP 和 apcli0 信道不一致导致连接失败。

现象：`dmesg` 中不断出现 `ProbeTimeoutAtJoinAction`，apcli0 始终无法关联。

原因：mtwifi 的 AP+Client 并发模式下，AP 和 Client 必须工作在同一信道。路由器 AP 默认信道为 2，而 BUAA-WiFi 在信道 9，导致连接失败。

解决：将 AP 的工作信道改为与 BUAA-WiFi 相同的信道：
```bash
uci set wireless.MT7986_1_1.channel='9'
uci commit wireless
wifi reload
```
注意：设备名是 `MT7986_1_1`，不是 `radio0`。可用 `uci show wireless` 确认实际名称。

### 正确连接步骤

```bash
# 1. 查看周围 WiFi（扫描）
iwpriv ra0 set SiteSurvey=1
sleep 3
iwpriv ra0 get_site_survey

# 2. 连接 BUAA-WiFi（不要加 ApCliEnable=0，会触发 netifd 级联，见坑 23）
iwpriv apcli0 set ApCliSsid="BUAA-WiFi"
iwpriv apcli0 set ApCliAuthMode=OPEN
iwpriv apcli0 set ApCliEncrypType=NONE
iwpriv apcli0 set ApCliEnable=1

# 3. 等待关联
sleep 5
iwpriv apcli0 stat
# 看到 Connected 即成功
```

**坑 7**：`wifi reload` 后接口需手动 up。每次执行 `wifi reload` 后，ra0 和 apcli0 可能处于 down 状态，需手动执行 `ifconfig ra0 up && ifconfig apcli0 up`，否则无法通信。这是 mtwifi 驱动的已知行为。

---

## 七、BUAA-WiFi Portal 认证

连上 BUAA-WiFi 只是物理层关联，还需要完成 Portal 认证（类似酒店 WiFi 的网页登录）。BUAA 使用的是深澜（Srun）认证系统，表面是一个 HTTP 请求，实际加密流程相当复杂。

### 安装 bash

**坑 8**：OpenWrt 默认 shell 是 ash（BusyBox），不支持 `function foo()` 等 bash 语法。执行脚本时报错：
```
syntax error: unexpected "("
```

解决：
```bash
opkg update
opkg install bash
```

### 第一版认证脚本：简化版（失败）

最初参考网上教程，写了一个简化版，只发送最基础的参数：

```bash
# 简化版——会返回 sign_error
RESULT=$(curl -k -s --noproxy '*' \
  "${GW}/cgi-bin/srun_portal?callback=cb&action=login\
&username=${USERNAME}&password=%7BMD5%7D${ENCRYPT_PWD}\
&ac_id=${AC_ID}&ip=${CLIENT_IP}&n=200&type=1&_=${TIMESTAMP}")
```

返回结果：
```json
{"error":"sign_error","error_msg":"签名错误"}
```

原因：Srun 系统要求提交两个额外字段：
- `info`：包含用户名、密码、IP、AC_ID 的 JSON，用 xTEA 算法加密后再 Base64 + 字符替换
- `chksum`：对上述所有参数拼接后计算 SHA1

缺少这两个字段直接返回 `sign_error`，网上很多简化版脚本都漏掉了这部分。

### 第二版：ENCRYPT_PWD 为空（失败）

修正了 `info` 和 `chksum` 之后，发现密码加密结果为空：

```bash
ENCRYPT_PWD=$(echo -n "$PASSWORD" | openssl md5 -hmac "$CHALLENGE" | awk '{print $2}')
```

**坑**：不同版本的 openssl 输出 HMAC-MD5 时格式不同：
- 旧版本：`(stdin)= abc123def456...`
- 新版本：`abc123def456...`（直接输出 hash）

用 `awk '{print $2}'` 只兼容旧格式。正确写法是用 `${var#*= }` 去掉前缀：
```bash
ENCRYPT_PWD=$(echo -n "$PASSWORD" | openssl md5 -hmac "$CHALLENGE" 2>/dev/null)
ENCRYPT_PWD=${ENCRYPT_PWD#*= }   # 兼容两种格式
```

### 第三版：完整实现（成功）

完整实现需要在 bash 里手写 xTEA 加密（没有现成的命令行工具）。参考 [SincereXIA/buaa-auth](https://github.com/SincereXIA/buaa-auth) 的 JS 版移植而来。

完整认证流程：
1. `GET /index_1.html` → 解析 `ac_id`（北航固定为 76，但动态获取更稳）
2. `GET /cgi-bin/get_challenge` → 获取 `challenge` token 和客户端 IP
3. `HMAC-MD5(密码, challenge)` → `ENCRYPT_PWD`
4. xTEA 加密 JSON → Base64 → 字符替换表映射 → `ENCRYPT_INFO`
5. SHA1 拼接所有参数 → `CHKSUM`
6. `GET /cgi-bin/srun_portal?action=login&...` 提交登录

成功返回：
```json
{"res":"ok","suc_msg":"login_ok","username":"22191017",...}
```

### buaa-login.sh 关键代码

完整脚本约 190 行，核心是在 bash 里手写 xTEA 算法。关键步骤摘要：

```bash
# Step 1: 获取 AC_ID（北航通常是 76）
INDEX=$(curl -k -s ... "${GW}/index_1.html?ad_check=1")
AC_ID=${INDEX#*ac_id=}; AC_ID=${AC_ID%%&*}
echo "$AC_ID" | grep -qE '^[0-9]+$' || AC_ID=76

# Step 2: 获取 challenge token
RESULT=$(curl -k -s ... "${GW}/cgi-bin/get_challenge?...&username=${USERNAME}&ip=&_=${TIMESTAMP}")
CHALLENGE=$(echo "$RESULT" | cut -d '"' -f4)

# Step 3: HMAC-MD5 加密密码（注意兼容两种 openssl 输出格式）
ENCRYPT_PWD=$(echo -n "$PASSWORD" | openssl md5 -hmac "$CHALLENGE" 2>/dev/null)
ENCRYPT_PWD=${ENCRYPT_PWD#*= }

# Step 4: xTEA 加密 info（bash 手写实现，约 100 行）
INFO='{"username":"'$USERNAME'","password":"'$PASSWORD'",...,"enc_ver":"srun_bx1"}'
ENCRYPT_INFO=$(l_func "$INFO" "$CHALLENGE")
ENCRYPT_INFO=$(echo -ne "$ENCRYPT_INFO" | openssl enc -base64 -A | tr "ABC...+/" "LVo...A")

# Step 5: SHA1 checksum
CHKSTR="${CHALLENGE}${USERNAME}${CHALLENGE}${ENCRYPT_PWD}${CHALLENGE}..."
CHKSUM=$(echo -n "$CHKSTR" | openssl dgst -sha1)
CHKSUM=${CHKSUM#*= }

# Step 6: 提交登录
curl -k -s ... "${GW}/cgi-bin/srun_portal?...&chksum=${CHKSUM}&info=%7BSRBX1%7D${URL_INFO}..."
```

### DNS 问题：dnsmasq 防 rebind 阻断了认证请求

现象：`curl https://gw.buaa.edu.cn/...` 报错 `Could not resolve host`，但直接 `curl https://10.200.21.4/...` 能成功。

原因：`gw.buaa.edu.cn` 解析结果是 `10.200.21.4`（私有 IP）。OpenWrt 的 dnsmasq 默认开启 DNS rebind 保护，拒绝公网域名解析到私有地址。本来是防 DNS 重绑定攻击的，但学校认证网关刚好就是私有 IP，被误杀了。

解决：将 `buaa.edu.cn` 加入 rebind 白名单：
```bash
uci add_list dhcp.@dnsmasq[0].rebind_domain='buaa.edu.cn'
uci commit dhcp
/etc/init.d/dnsmasq restart
```

### 运行认证脚本

```bash
bash /usr/sbin/buaa-login.sh -u 学号 -p 密码
```

成功返回 `"res":"ok","suc_msg":"login_ok"` 即认证成功。

---

## 八、libopenssl 版本冲突导致系统网络瘫痪

**坑 9**：这是整个过程中后果最严重的一个操作。

### 事故经过

在尝试离线安装 bash 时，因为软件源不可用，手动下载了 `libopenssl3` 的 ipk 包上传安装。然而：
- 系统原版：`libopenssl3` 3.0.16
- 手动上传版本：3.0.19

版本不兼容，强制安装导致 OpenSSL 共享库符号缺失：

```
libssl.so.3: undefined symbol: OPENSSL_sk_num
```

后果：
- `curl` 失效（依赖 OpenSSL）
- `wget` 失效（返回错误码 5 或 127）
- `opkg update` 失效
- 几乎所有需要 HTTPS 的操作全部失败

### 临时绕过（有限效果）

```bash
opkg update --no-check-certificate
```

但根本问题未解决，SSL 库仍然损坏。

### 根本解决方案

重刷固件：
1. 进入 uboot（按住 RESET 上电）
2. 重新上传 ImmortalWrt 固件
3. 固件刷入后系统恢复干净状态

### 教训

别离线装系统基础库（libc、libssl 等），版本不对就是灾难。先用手机热点让路由器联网，`opkg update && opkg install bash`，老老实实走包管理。

---

## 九、重刷后正确流程

### 9.1 安装依赖

```bash
opkg update && opkg install bash
```

### 9.2 配置 apcli0 加入 OpenWrt WAN zone

**坑 11**：apcli0 用 iwpriv 手动配置，绕过了 UCI，不在 OpenWrt 的网络管理体系里。ImmortalWrt 24.10 使用 nftables（fw4）管理防火墙，forward 链默认 `policy drop`。apcli0 不在任何防火墙 zone 里，所有 LAN→apcli0 的转发被丢弃。

**坑 12**：iptables MASQUERADE 规则在这个版本上完全无效。ImmortalWrt 24.10 用的是 nftables，iptables 和 nftables 是两套独立系统，手动加的 `iptables -t nat -A POSTROUTING -o apcli0 -j MASQUERADE` 对 nftables 没有任何影响。

正确做法：通过 UCI 将 apcli0 注册为 wwan 接口并加入 WAN zone：

```bash
uci set network.wwan=interface
uci set network.wwan.device='apcli0'
uci set network.wwan.proto='dhcp'
uci add_list firewall.@zone[1].network='wwan'
uci commit network
uci commit firewall
/etc/init.d/network reload
sleep 5
/etc/init.d/firewall restart
```

验证（应看到 apcli0 出现在 WAN zone 规则中）：

```bash
nft list ruleset | grep apcli0
# 应输出类似：oifname { "eth1", "apcli0" } ... accept
```

### 9.3 配置持久化 DNS

**坑 13**：`/etc/resolv.conf` 是软链接，指向 `/tmp/resolv.conf`，每次网络重启后被 netifd 覆盖。需要通过 UCI 配置 dnsmasq 的上游 DNS：

```bash
uci set dhcp.@dnsmasq[0].server='202.112.128.51'
uci set dhcp.@dnsmasq[0].noresolv='1'
uci commit dhcp
/etc/init.d/dnsmasq restart
```

### 9.4 连接 BUAA-WiFi

```bash
# 1. 扫描信道（找到 BUAA-WiFi 所在信道）
iwpriv ra0 set SiteSurvey=1 && sleep 3 && iwpriv ra0 get_site_survey

# 2. 设置 AP 信道与 BUAA-WiFi 一致（例如信道 9）
uci set wireless.MT7986_1_1.channel='9'
uci commit wireless
wifi reload
sleep 3
ifconfig ra0 up && ifconfig apcli0 up

# 3. iwpriv 关联 BUAA-WiFi（不要加 ApCliEnable=0，见坑 23）
iwpriv apcli0 set ApCliSsid="BUAA-WiFi"
iwpriv apcli0 set ApCliAuthMode=OPEN
iwpriv apcli0 set ApCliEncrypType=NONE
iwpriv apcli0 set ApCliEnable=1
sleep 5

# 4. 让 netifd 接管 DHCP（不要手动跑 udhcpc，会与 netifd 冲突）
ifup wwan
```

**坑 14**：wwan 配置为 `proto=dhcp` 后，netifd 会自动管理 apcli0 的 DHCP。如果脚本里再手动跑 `udhcpc -i apcli0`，两者会冲突导致 IP 不稳定。正确做法：iwpriv 关联后执行 `ifup wwan` 让 netifd 接管。

### 9.5 Portal 认证

```bash
bash /usr/sbin/buaa-login.sh -u 学号 -p 密码
```

成功返回 `"res":"ok","suc_msg":"login_ok"` 即认证成功。

---

## 十、自动化脚本与开机自启

### 路由器有网，但 Mac 连 WiFi 没网

这个问题排查了比较久。脚本全部跑通了，路由器本身能 ping 通 8.8.8.8，Portal 认证也成功，但 Mac 连上 ImmortalWrt-2.4G 之后完全没有网络。

**第一反应（错的）：防火墙问题**

第一个念头是 NAT 没配好，于是加了 iptables 规则：
```bash
iptables -t nat -A POSTROUTING -o apcli0 -j MASQUERADE
```
没有任何效果。后来想起来这个版本用的是 nftables（fw4），iptables 规则根本不生效——iptables 和 nftables 是两套完全独立的系统，写进去的规则对 nftables 来说是透明的。这就是坑 12 里的问题。

**重新审视：br-lan 里没有 WiFi 接口**

换了思路，检查网桥状态：
```bash
brctl show br-lan
```
输出：
```
bridge name     bridge id               STP enabled     interfaces
br-lan          7fff.10823d7dd695       no              lan4
                                                        lan2
                                                        lan3
                                                        lan1
```

br-lan 里只有 lan1-4，没有 ra0（2.4G WiFi）和 rax0（5G WiFi）。

正常情况下，WiFi 的 AP 接口应该桥接进 br-lan，Mac 连上 WiFi 后才能和路由器在同一个 L2 网络，才能拿到 DHCP 地址并转发流量。ra0/rax0 不在 br-lan，相当于 WiFi 是孤立的，和有线 LAN 完全隔离，自然没网。

**手动加入测试：**
```bash
brctl addif br-lan ra0     # 成功
brctl addif br-lan rax0    # 报错：Invalid argument
```
rax0 报错是因为它的状态是 DOWN，需要先拉起来：
```bash
ifconfig rax0 up
brctl addif br-lan rax0    # 成功
```

手动加完后，Mac 立刻能上网了。

**坑 18 根本原因：mtwifi 的桥接缺陷**

标准的 mac80211 驱动会通过 hostapd + netifd 的联动自动把 AP 接口加入 br-lan。mtwifi 是 MediaTek 闭源驱动，跳过了这个步骤——`wifi up` 后接口存在、UCI 配置了 `network='lan'`，但 mtwifi 就是不执行桥接操作。

LuCI 界面会显示"设备未激活 / 已禁用"。这不是误报——它反映的是 netifd 的真实状态：`mtwifi.sh` 的 `wireless_add_vif` 在接口存在前就被调用，导致 netifd 注册失败，ra0/rax0 既没被桥接也未被 netifd 纳管。（详见坑 20 和第十三节优化）

持久化方案：修复 mtwifi.sh 异步竞争 + rc.local 兜底桥接。手动加是临时的，重启就丢失。根本修复见第十三节。rc.local 里同时保留 `brctl addif` 作为兜底。

### 三个脚本说明

| 脚本 | 路径 | 作用 |
|------|------|------|
| buaa-login.sh | /usr/sbin/buaa-login.sh | Portal 认证（调用 Srun API） |
| buaa-connect.sh | /usr/sbin/buaa-connect.sh | 连接主流程：iwpriv 关联 → ifup wwan → Portal 认证，含 5 次重试 |
| buaa-watchdog.sh | /usr/sbin/buaa-watchdog.sh | cron 每分钟触发，HTTP 检测断网自动重连 |

### rc.local 开机启动

**坑 15**（mtwifi br-lan 桥接缺陷）：`wifi up` 后 ra0/rax0 不自动加入 br-lan。

现象：路由器本身能上网（apcli0 认证成功，ping 8.8.8.8 OK），但 Mac 连上 ImmortalWrt-2.4G 或 5G 完全没有网络。

原因：mtwifi 驱动在 `wifi up` 时会创建 ra0/rax0 接口，但不会自动将它们加入 br-lan 网桥。标准 mac80211 驱动会通过 hostapd + netifd 自动完成桥接，mtwifi 跳过了这一步。结果：LAN 客户端发出的包无法通过 br-lan 路由到 apcli0，转发完全失效。

验证方法：`brctl show br-lan` 查看接口列表，正常应有 lan1-4 + ra0 + rax0，故障时只有 lan1-4。

解决方案：根本修复是在 `/lib/netifd/wireless/mtwifi.sh` 里让 `wireless_add_vif` 在接口就绪后才调用（详见第十三节）。rc.local 保留 `brctl addif` 作为兜底：

```bash
#!/bin/sh

# 等待 ra0/rax0 就绪并加入 br-lan（兜底，防止 mtwifi 桥接失败）
for iface in ra0 rax0; do
    i=0
    while [ $i -lt 30 ]; do
        [ -e /sys/class/net/$iface ] && break
        sleep 1
        i=$((i+1))
    done
    ifconfig $iface up 2>/dev/null
    brctl addif br-lan $iface 2>/dev/null
done

# 等待 apcli0 接口就绪（最多 120s）
i=0
while [ $i -lt 120 ]; do
    [ -e /sys/class/net/apcli0 ] && break
    sleep 2
    i=$((i+2))
done

bash /usr/sbin/buaa-connect.sh

# watchdog 由 cron 管理，不再在此后台启动
# 部署时需添加 crontab：* * * * * /usr/sbin/buaa-watchdog.sh
exit 0
```

查看连接日志：
```bash
logread -e BUAA
```

### steering_daemon 进程堆积

**坑 22**：每次 ifup wwan 触发 fw4 reload，steering_daemon 新实例不退出，堆积导致 WiFi 10 秒断连循环。

现象：脚本跑完后，apcli0 每隔约 10 秒就出现一次 connect/disconnect，永远无法稳定关联 BUAA-WiFi。`dmesg` 里循环出现关联成功和断开的日志。

根本原因：每次执行 `ifup wwan`，netifd 会触发防火墙重载（`/etc/init.d/firewall reload`）。firewall reload 会拉起 `steering_daemon`（mtwifi 的 AP 管理辅助守护进程），但旧的 steering_daemon 进程不会退出，只是又启动了一个新的实例。

多次重连后：
```bash
ps | grep steering_daemon
# 可能出现 7 个 steering_daemon 进程同时运行
```

多个 steering_daemon 实例同时存在、相互竞争 WiFi 控制权，最终让 apcli0 陷入 10 秒一次的 conn/disconn 循环。

临时解决：
```bash
killall steering_daemon
```
立即停止抖动，apcli0 恢复稳定关联。

在脚本中的处理：每次执行 `ifup wwan` 后，等待 1~2 秒再 kill 掉所有残留实例：
```bash
ifup wwan
sleep 2
killall steering_daemon 2>/dev/null
```

---

### iwpriv ApCliEnable=0 触发 netifd 级联

**坑 23**：脚本中的 `iwpriv apcli0 set ApCliEnable=0` 会触发 netifd 级联，引发 WiFi 循环。

现象：`buaa-connect.sh` 早期版本在重新关联 WiFi 前会先执行 `ApCliEnable=0`，每次脚本运行后路由器 WiFi 就挂掉。

触发链：

```
iwpriv apcli0 set ApCliEnable=0
  → apcli0 接口断开
  → netifd 检测到 wwan 接口的 DHCP 心跳丢失
  → netifd 触发 ifdown wwan
  → /etc/init.d/firewall reload（netifd hook）
  → fw4 reload 启动新的 steering_daemon（旧的不退出）
  → 多个 steering_daemon 竞争控制 apcli0
  → WiFi 进入 conn/disconn 循环，无法稳定关联
```

修复方案：去掉脚本中的 `iwpriv apcli0 set ApCliEnable=0`，直接设置 SSID 参数，用轮询代替 sleep 固定等待：

```bash
# 错误写法（会触发 netifd 级联）
iwpriv apcli0 set ApCliEnable=0
iwpriv apcli0 set ApCliSsid="BUAA-WiFi"
iwpriv apcli0 set ApCliEnable=1
sleep 10  # 等 10 秒，不知道有没有连上

# 正确写法（去掉 Enable=0，改用状态轮询）
iwpriv apcli0 set ApCliSsid="BUAA-WiFi"
iwpriv apcli0 set ApCliAuthMode=OPEN
iwpriv apcli0 set ApCliEncrypType=NONE
iwpriv apcli0 set ApCliEnable=1

# 轮询等待关联（替代固定 sleep）
wait_associated() {
    local i=0
    while [ $i -lt 30 ]; do
        iwpriv apcli0 stat 2>/dev/null | grep -q "Connected" && return 0
        sleep 2
        i=$((i+2))
    done
    return 1
}
wait_associated && echo "关联成功" || echo "关联超时"
```

`ApCliEnable=0` 看着像是"先重置再配置"的常规操作，但 netifd 会把它当成接口物理断开，后面一连串防火墙重载全被触发。其实 mtwifi 的 apcli0 不用 Enable=0 也能重新配 SSID，直接赋值参数再 Enable=1 就行。

---

### watchdog 检测方式：HTTP 而非 ping

BUAA Portal 认证过期后，Srun 系统会劫持所有 HTTP 流量并重定向到认证页。此时 ping 8.8.8.8 仍然可能成功（ICMP 报文不会被拦截），但 HTTP 请求全部被劫持，实际上网络已经"断了"。

用 ping 检测的问题：
```bash
ping -c 1 -W 3 8.8.8.8 &>/dev/null && echo "有网"
# 认证失效后 ping 可能仍然成功，watchdog 误判为"网络正常"，不重新认证
```

正确做法：HTTP 检测
```bash
HTTP_CODE=$(curl -k -s -o /dev/null -w "%{http_code}" \
    --max-time 5 --noproxy '*' https://www.baidu.com 2>/dev/null)
if [ "$HTTP_CODE" = "200" ]; then
    echo "网络正常"
else
    echo "网络异常（状态码: $HTTP_CODE），触发重连"
fi
```

这样即使 ping 通了，只要 HTTP 被劫持（返回 302/401 等），watchdog 也会触发重连。

---

## 十一、错误汇总

| # | 错误 | 原因 | 解决方案 |
|---|------|------|---------|
| 1 | `mtd read` 命令不存在 | OpenWrt mtd 工具无 read 子命令 | 改用 `dd if=/dev/mtdX` |
| 2 | `scp` 报 sftp-server not found | 路由器无 sftp-server | 加 `-O` 参数用 legacy 协议 |
| 3 | uboot 刷入漏掉 `mtd erase FIP` | 参考了错误的教程 | 按官方教程，先 erase 再 write |
| 4 | 选了 Pre-release 固件 | GitHub 默认显示最新（非稳定）版 | 找标注 Latest release 的稳定版 |
| 5 | BUAA-Mobile 无法连接 | mtwifi 不支持 802.1X/PEAP | 只能用 BUAA-WiFi（Portal 认证） |
| 6 | apcli0 持续 ProbeTimeout | AP 和 Client 信道不一致 | `uci set wireless.MT7986_1_1.channel='9'`（设备名不是 radio0） |
| 7 | wifi reload 后接口 down | mtwifi 驱动行为 | 手动 `ifconfig ra0 up && ifconfig apcli0 up` |
| 8 | bash 脚本语法错误 | 系统只有 ash，不是 bash | `opkg install bash` |
| 9 | libopenssl 版本冲突系统瘫痪 | 手动安装了版本不匹配的 3.0.19 | 重刷固件，正确方式：联网后 opkg 安装 |
| 10 | uboot 页面 404 | 浏览器缓存了旧的 LuCI 页面 | 用无痕模式访问 |
| 11 | LAN 客户端无法上网 | apcli0 用 iwpriv 配置，未加入 WAN zone，nftables forward 默认 drop | 通过 UCI 创建 wwan 接口并加入 WAN zone |
| 12 | iptables MASQUERADE 无效 | ImmortalWrt 24.10 使用 nftables，iptables 规则不生效 | 不要用 iptables，通过 UCI/fw4 配置 NAT |
| 13 | resolv.conf 重启后 DNS 丢失 | 软链接到 tmpfs，被 netifd 覆盖 | UCI 配置 dnsmasq 上游 DNS |
| 14 | 手动 udhcpc 与 netifd 冲突 | wwan proto=dhcp 后 netifd 也管理 DHCP | iwpriv 关联后 `ifup wwan` 让 netifd 统一管理 |
| 15 | 认证返回 sign_error | 缺少 info（xTEA）和 chksum（SHA1）字段 | 实现完整 xTEA+SHA1+HMAC-MD5 认证协议 |
| 16 | ENCRYPT_PWD 为空 | openssl 不同版本输出格式不同，awk 不兼容新格式 | `${var#*= }` 兼容两种格式 |
| 17 | curl 无法解析 gw.buaa.edu.cn | dnsmasq rebind 保护拦截私有 IP 域名 | `uci add_list dhcp.@dnsmasq[0].rebind_domain='buaa.edu.cn'` |
| 18 | Mac 连 WiFi 完全没网 | mtwifi 不自动将 ra0/rax0 加入 br-lan，WiFi 与 LAN 隔离 | 修复 mtwifi.sh + rc.local brctl addif 兜底 |
| 19 | rax0 无法 brctl addif（Invalid argument） | rax0 处于 DOWN 状态 | 先 `ifconfig rax0 up`，再 `brctl addif` |
| 20 | LuCI 显示"设备未激活/已禁用" | mtwifi.sh 异步竞争：wireless_add_vif 在接口存在前被调用 | 修改 mtwifi.sh，wireless_add_vif 前加等待循环 |
| 21 | 认证过期但 watchdog 不触发重连 | ping 不被 Portal 拦截，ICMP 仍通但 HTTP 被劫持 | watchdog 改用 HTTP 检测 |
| 22 | WiFi 每 10 秒 conn/disconn 循环 | ifup wwan 触发 fw4 reload → steering_daemon 堆积 | 每次 ifup wwan 后 killall steering_daemon |
| 23 | 脚本运行后 WiFi 挂掉无法恢复 | ApCliEnable=0 触发 netifd 级联 → steering_daemon 堆积 | 去掉所有 ApCliEnable=0，直接设参数后 Enable=1 |
| 24 | 访问管理页面跳转到北航认证页 | 调试过程中路由器状态被搞乱 | 重启路由器 |

---

## 十二、关键知识点

### mtwifi vs mac80211

| | mac80211（标准） | mtwifi（MTK 闭源） |
|--|---|---|
| 接口 | nl80211 | iwpriv |
| WPA-Enterprise | 支持 | 不支持 |
| hostapd | 标准集成 | 私有替代 |
| 开源 | 是 | 否 |
| 适用范围 | 通用 | 仅 MTK 芯片 |

### AP+Client 并发的信道限制

MT7986A 在 AP+Client 并发模式下，AP 和 Client 必须工作在同一信道。这是硬件限制，与驱动无关。连接学校 WiFi 时，先用手机扫描确认目标 SSID 的信道，再将路由器 AP 信道设置为相同值。

### BUAA-WiFi 认证流程（Srun/深澜系统）

```
1. GET /index_1.html → 获取 ac_id
2. GET /cgi-bin/get_challenge → 获取 challenge token + 客户端 IP
3. 计算：
   - password = HMAC-MD5(原密码, challenge)
   - info = xTEA加密(JSON信息, challenge) → base64 → 字符替换
   - chksum = SHA1(challenge+用户名+challenge+密码+...+info)
4. GET /cgi-bin/srun_portal?action=login&... → 完成认证
```

---

## 十三、优化迭代

跑通之后又折腾了几轮。

---

### 优化 1：修复 mtwifi.sh 让 LuCI 显示正常

现象：路由器有网，WiFi 客户端能上网，但 LuCI 无线页面一直显示"设备未激活/已禁用"。

排查过程：

最初以为是防火墙问题，加了 iptables MASQUERADE 规则，无效（nftables 体系下 iptables 透明）。

转而检查 br-lan：
```bash
brctl show br-lan
# 输出：只有 lan1-4，没有 ra0/rax0
```

手动加入后 WiFi 恢复正常：
```bash
brctl addif br-lan ra0
ifconfig rax0 up && brctl addif br-lan rax0
```

说明 mtwifi 把 ra0/rax0 创建出来了，但就是没桥接到 br-lan。LuCI 显示"未激活"其实没说错——netifd 那边 `wireless_add_vif` 就没成功，接口既没桥接也没被 netifd 管到。

根本原因：阅读 `/lib/netifd/wireless/mtwifi.sh`，发现 `drv_mtwifi_setup` 的执行顺序：

```bash
json_dump | /sbin/mtwifi_cfg setup   # 异步创建 ra0（立刻返回，但接口还没出现）

for_each_interface ap mtwifi_vif_ap_config
  └─ wireless_add_vif(ra0)           # 此时 ra0 不存在，netifd 桥接失败
wireless_set_up                      # netifd 标记完成，但状态是错的
```

`mtwifi_cfg setup` 是异步的，接口在后台创建，但代码不等它就继续往下跑了。

修复方案：在 `mtwifi_vif_ap_config` 函数里，对每个接口单独等待它出现后再调用 `wireless_add_vif`：

```bash
# 修改 /lib/netifd/wireless/mtwifi.sh
# 在 mtwifi_vif_ap_config 的 if [ -n "$ifname" ]; then 块里加：

    if [ -n "$ifname" ]; then
        local i=0
        while [ $i -lt 30 ] && [ ! -e "/sys/class/net/$ifname" ]; do
            sleep 1
            i=$((i+1))
        done
        ifconfig "$ifname" up 2>/dev/null
        logger -t "netifd-mtwifi" "add $ifname to vifidx $name"
        wireless_add_vif "$name" "$ifname"
    fi
```

之所以在 `mtwifi_vif_ap_config` 里加而不是 `drv_mtwifi_setup` 里统一等，是因为每个接口等自己的就行，ra0 等 ra0，rax0 等 rax0，不用提前知道有几个接口，改动也最小。

验证：修复后日志出现：
```
netifd-mtwifi: add rax0 to vifidx 0
netifd: Wireless device 'MT7986_1_2' is now up
```
LuCI 正确显示信道、BSSID、已连接站点。

---

### 优化 2：rc.local 去掉 `wifi up`，让系统自己管

发现：mtwifi.sh 修好后，LuCI 一度显示正常，但重启后又出现：
```
netifd: Wireless device 'MT7986_1_1' is now down
```

通过日志时间戳定位：这条 `is now down` 出现在 rc.local 调用 `wifi up` 的时刻。

原因：rc.local 的 `wifi up` 在 netifd 初始化完成后又触发了一次 teardown + setup，第二次 setup 里 `mtwifi_cfg setup` 再次异步创建接口，导致 netifd 把设备标记为 down。两次初始化互相干扰。

修复：删掉 rc.local 里的 `wifi up`，让 netifd 在系统启动时自己管理无线初始化。rc.local 只负责等 apcli0 出现后运行认证脚本：

```bash
# 修复后的 rc.local（去掉 wifi up，保留 brctl 作为兜底）
for iface in ra0 rax0; do
    i=0
    while [ $i -lt 30 ]; do
        [ -e /sys/class/net/$iface ] && break
        sleep 1
        i=$((i+1))
    done
    ifconfig $iface up 2>/dev/null
    brctl addif br-lan $iface 2>/dev/null   # 兜底，netifd 已桥接则此命令无害
done

i=0
while [ $i -lt 120 ]; do
    [ -e /sys/class/net/apcli0 ] && break
    sleep 2
    i=$((i+2))
done

bash /usr/sbin/buaa-connect.sh
exit 0
```

---

### 优化 3：去掉 `wait_associated` 的 60 秒无效等待

发现：查看启动日志，`buaa-connect.sh` 开始运行到 apcli0 关联成功之间有约 60 秒空窗期。

原因：`wait_associated()` 的设计逻辑是"先等 60 秒看 apcli0 能不能自己关联上，不行再主动连"。但 mtwifi 驱动从不自动关联，apcli0 的 RSSI 在主动连接前永远是 0，这 60 秒完全是在空等。

```bash
# 原来：等 30 次 × 2 秒 = 60 秒才放弃
wait_associated() {
    for i in $(seq 1 30); do
        rssi=$(iwpriv $IFACE stat 2>/dev/null | grep "Rssi:" | awk '{print $2}')
        [ -n "$rssi" ] && [ "$rssi" != "0" ] && return 0
        sleep 2
    done
    return 1
}
```

这个等待对 watchdog 重调场景有意义（apcli0 可能还关联着，一次检查就能跳过重连），但对开机冷启动完全没用。

```bash
# 修复后：检查一次，立刻判断
wait_associated() {
    rssi=$(iwpriv $IFACE stat 2>/dev/null | grep "Rssi:" | awk '{print $2}')
    [ -n "$rssi" ] && [ "$rssi" != "0" ] && return 0
    return 1
}
```

效果：开机启动时间缩短约 60 秒，watchdog 重连场景行为不变。

---

## 十四、回头看

踩了 24 个坑，回头看基本就两个根源：

### mtwifi 哪哪都跟标准不一样

用 mtwifi 就得接受它和 mac80211 是两个世界。802.1X 不支持、iw/wpa_supplicant 不能用、AP 和 Client 必须同信道、wifi reload 后接口不自己起来、wifi up 后 ra0/rax0 不进 br-lan、steering_daemon 不会自己退出、ApCliEnable=0 一发就炸 netifd……全是驱动层的问题，改不了，只能在脚本里一个一个绕。

### iptables 在 ImmortalWrt 24.10 上是废的

这个版本用 nftables（fw4），iptables 和 nftables 两套系统互不相干。手动加的 iptables 规则对 nftables 完全没用，所有东西——接口、防火墙 zone、DNS——都得走 UCI，netifd 和 fw4 才能管得到。

### 最后跑起来的样子

开机后 netifd 自己拉起无线，mtwifi.sh 等接口出来再桥接，rc.local 等 apcli0 就绪后跑 connect.sh 关联 + 认证，cron 每分钟 watchdog 用 HTTP 检测保活。Mac 连上 WiFi 直接能用，不用再管。

---

## 十五、稳定性优化（2026-03-31）

功能跑通后又改了几个地方，主要是怕长期跑出问题。

### 优化 1：watchdog 检测方式 ping→HTTP

文档坑 21 记录了 Portal 过期后 ping 仍通但 HTTP 被劫持的问题，但 watchdog 脚本一直没改过来。改用 `curl -w "%{http_code}"` 检测 HTTPS 返回码，Portal 过期时 HTTP 被劫持返回非 200，能正确触发重连。

### 优化 2：删除 connect.sh 中的 ApCliEnable=0

文档坑 23 分析了 `ApCliEnable=0` 的级联危害（netifd 误判断线 → fw4 reload → steering_daemon 堆积 → WiFi 循环），但脚本里一直没删。删除后直接设置 SSID 参数再 `Enable=1`，并将单次检查改为轮询等待关联（最多 15 秒）。

### 优化 3：watchdog 从后台死循环改为 cron 触发

原来 watchdog 是 rc.local 里 `bash buaa-watchdog.sh &` 放到后台的 while-true 循环。进程崩溃（OOM、异常、误杀）后断线重连永久失效。

重写为单次检测脚本，由 cron 每分钟触发。即使上一次崩了，下一分钟也会重新拉起。PID 文件 + `trap` 防止并发。

部署时在 LuCI 系统 → 计划任务中添加：
```
* * * * * /usr/sbin/buaa-watchdog.sh
```

### 优化 4：日志从文件改为 logger

原来日志通过 `tee -a` 和 `>>` 写入 `/var/log/buaa-connect.log`。`/var` 是 tmpfs（内存），长期运行有膨胀风险，且多处写同一文件缺乏统一管控。

改用 `logger -t BUAA` 写系统日志，logd 自己管环形缓冲区（默认 64KB），不会撑爆内存。查看日志：
```bash
logread -e BUAA
```

BusyBox logger 有个坑：消息以 `-` 开头（如 `"--- 第 1/5 次 ---"`）会被 BusyBox logger 当作选项参数报 `unrecognized option`。解决方法是用管道 `echo "$msg" | logger -t TAG` 代替 `logger -t TAG "$msg"`，绕过参数解析。

### 验证

reboot 后日志时间线：

```
01:55:28  rc.local → connect.sh 启动
01:55:30  内核 apcli0 关联（Channel=9）
01:55:31  WiFi 已关联
01:55:36  DHCP 获取 IP 10.34.115.73
01:55:41  Portal 认证成功（login_ok）
01:56:25  cron 首次触发 watchdog → 网络正常
```

开机到能上网 13 秒，cron 一分钟后接管 watchdog，没报错。

---

## 参考资料

- [官方刷机教程 - emtips.net](https://emtips.net/锐捷系列路由器刷机教程)
- [ImmortalWrt GitHub](https://github.com/immortalwrt/immortalwrt)
- [NekokeCore uboot for X60 Pro](https://www.123pan.com/s/jbA3jv-qBao)（提取码：MAWd）
- [SincereXIA/buaa-auth](https://github.com/SincereXIA/buaa-auth)
- [hobeedzc/BUAALogin](https://github.com/hobeedzc/BUAALogin)
- [immortalwrt-mt798x 项目](https://github.com/hanwckf/immortalwrt-mt798x)
