# Xray VLESS Auto Deploy

One-click deploy Xray with VLESS+Reality and optional Cloudflare Tunnel support.

## Features

- **VLESS+Reality+XTLS-Vision** — direct connection, strongest anti-detection
- **VLESS+WebSocket** — via Cloudflare Tunnel, bypass all inbound port restrictions
- Auto-generate all credentials (UUID, keys, short ID)
- Systemd service with auto-restart
- Credential file at `/etc/xray/.credentials`

## Quick Start

```bash
# One-liner install
curl -L https://raw.githubusercontent.com/Carlingwang/xray-deploy/main/setup.sh | sudo bash
```

Or clone and run:

```bash
git clone https://github.com/Carlingwang/xray-deploy.git
cd xray-deploy
sudo bash setup.sh
```

## Cloudflare Tunnel (Optional)

If your server's inbound ports are blocked (e.g. Alibaba Cloud security group):

1. Create a tunnel in Cloudflare Dashboard → Zero Trust → Networks → Tunnels
2. Get the tunnel token
3. Install cloudflared service:
   ```bash
   cloudflared service install <YOUR_TOKEN>
   ```
4. Configure public hostname in the dashboard:
   - **Service**: `http://localhost:10000`
   - **Path**: leave empty
5. After setup, use the WebSocket subscription link

## Subscription Links

After setup, check `/etc/xray/.credentials` for your credentials, then build links:

### Direct (VLESS+Reality)
```
vless://UUID@SERVER_IP:443?type=tcp&security=reality&sni=www.microsoft.com&fp=chrome&pbk=PUBLIC_KEY&sid=SHORT_ID&flow=xtls-rprx-vision#Xray-Reality
```

### Cloudflare Tunnel (VLESS+WS)
```
vless://UUID@YOUR_DOMAIN:443?type=ws&security=tls&sni=YOUR_DOMAIN&fp=chrome&path=/ws#Xray-CF-WS
```

## Manage

```bash
# Check status
systemctl status xray
systemctl status cloudflared

# View credentials
cat /etc/xray/.credentials

# Restart
systemctl restart xray

# View logs
journalctl -u xray -f
```

## Requirements

- Linux (x86_64 / aarch64)
- Root access
- (Optional) Cloudflare account for tunnel mode

## License
我有一台新的 AWS Lightsail / EC2 Ubuntu 服务器，想搭建一套自用代理，并且要做成“机场式订阅”，不是单个直链。

目标：
1. 主协议使用 VLESS + REALITY + Vision，监听 TCP 443。
2. 同时部署一条 Hysteria2，监听 UDP 443。
3. 使用我自己的域名，域名已经托管在 Cloudflare。
4. 不要复用已有业务域名，必须使用新的专用域名：
   - 节点域名：edge-tyo-01.example.com，Cloudflare 里必须是 DNS only / 灰云。
   - 订阅域名：sub.example.com，走 Cloudflare Worker。
5. 订阅链接必须是长 token 的形式，类似：
   https://sub.example.com/api/v1/client/subscribe?token=<64位随机token>
6. 订阅路径不能用 /sub 这种容易被扫到的短路径。
7. 订阅必须支持多客户端：
   - Shadowrocket / 小火箭：Base64 节点列表订阅。
   - NekoBox：生成 NekoBox 可扫码导入订阅二维码。
   - Clash Meta for Android / Mihomo：生成 Clash YAML 订阅和二维码。
   - 同时生成单节点 VLESS 二维码和 Hysteria2 二维码，方便测试。
8. 最后把 Cloudflare Worker 项目、二维码、README 备份到一个私有 GitHub 仓库，并写好项目介绍。

执行要求：
1. 先检查服务器信息、SSH 私钥、用户名和公网 IP。
2. 先执行：
   sudo apt update
   sudo apt upgrade -y
3. 在 AWS Lightsail / EC2 防火墙里开放：
   - TCP 443
   - UDP 443
   - 如需备用订阅服务，可开放 TCP 8443
4. Cloudflare DNS：
   - 新增 edge-tyo-01.example.com A 记录到服务器公网 IP，必须灰云，仅 DNS。
   - 新增 sub.example.com，用于 Cloudflare Worker，必须橙云代理。
   - 不要修改已有业务域名。
5. 在服务器安装：
   - Xray-core
   - Hysteria2
   - certbot
   - nginx，可选，只作为备用订阅服务
6. 为 edge-tyo-01.example.com 签 Let's Encrypt 证书，给 Hysteria2 使用。
7. 生成新的：
   - VLESS UUID
   - REALITY X25519 private/public key
   - REALITY short ID
   - Hysteria2 password
   - 订阅 token
8. 配置 Xray：
   - VLESS
   - REALITY
   - Vision flow: xtls-rprx-vision
   - TCP 443
   - SNI 可用 www.microsoft.com
   - client fingerprint 使用 chrome
9. 配置 Hysteria2：
   - UDP 443
   - TLS 证书使用 edge-tyo-01.example.com 的证书
   - password auth
10. 配置 Cloudflare Worker：
   - /api/v1/client/subscribe?token=... 返回 Base64 节点列表
   - /api/v1/client/clash?token=... 返回 Clash/Mihomo YAML
   - token 错误或路径错误返回 404
   - 响应头包含：
     cache-control: no-store
     subscription-userinfo: upload=0; download=0; total=...; expire=...
11. Base64 订阅内容包含：
   - vless://...
   - hysteria2://...
12. Clash YAML 内容包含：
   - VLESS REALITY 节点
   - Hysteria2 节点
   - proxy-groups
   - rules
13. 生成二维码：
   - subscription.png：普通 HTTPS Base64 订阅，给 Shadowrocket。
   - nekobox-subscription.png：NekoBox 订阅导入二维码，格式优先用：
     clash://install-config?url=<Base64订阅URL>&name=<名称>
   - clash-meta-plain-url.png：Clash Meta for Android 应用内扫码用，内容是纯 HTTPS Clash YAML 订阅 URL。
   - vless-node.png：单条 VLESS 节点二维码。
   - hysteria2-node.png：单条 Hysteria2 节点二维码。
14. 验证：
   - systemctl is-active xray hysteria-server nginx
   - ss -lntup 确认 TCP 443、UDP 443 正常监听
   - curl 验证 Worker 正确 token 返回 200
   - curl 验证错误 token 返回 404
   - curl 拉取 Base64 订阅并解码，确认节点链接正确
   - curl 拉取 Clash YAML，确认内容正确
15. README 必须写清楚：
   - 项目用途
   - 域名规划
   - 协议说明
   - 各客户端二维码怎么用
   - Worker 如何部署
   - 服务器关键配置文件路径
   - DNS 注意事项
   - 安全提示
   - 泄露后的轮换 checklist
16. GitHub：
   - 创建私有仓库
   - 不要提交 .wrangler/cache、本机授权缓存、node_modules
   - 提交 README、worker 代码、二维码和链接文本
   - 推送到 GitHub 私有仓库
   - 最后确认仓库 visibility 是 PRIVATE

特别注意：
1. 不要修改已有业务域名。
2. 节点域名必须灰云，不能走 Cloudflare 代理。
3. 订阅域名可以橙云，并由 Worker 接管。
4. 不要把普通 HTTPS 订阅二维码当成所有客户端通用二维码。
5. Shadowrocket、NekoBox、Clash Meta for Android 的二维码要分开生成。
6. Clash Meta for Android 应用内扫码通常需要扫纯 HTTPS Clash YAML URL，不要扫 clash://install-config。
7. NekoBox 可以用 clash://install-config?url=... 这类 deep link。
8. 所有 token、UUID、密码、REALITY key 都要新生成，不要复用旧的。
9. 如果中途发现某个域名原来已有用途，必须立即停止并换新域名。
10. 最后给我输出：
    - 订阅 URL
    - 各二维码文件路径
    - GitHub 私有仓库地址
    - 服务状态
    - 验证结果

MIT
