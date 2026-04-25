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

MIT
