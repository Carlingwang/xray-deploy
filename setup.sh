#!/bin/bash
set -e

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

echo -e "${GREEN}=== Xray + Cloudflare Tunnel Auto Setup ===${NC}"

# Check root
if [ "$EUID" -ne 0 ]; then
  echo -e "${RED}Please run as root${NC}"
  exit 1
fi

# Detect architecture
ARCH=$(uname -m)
case $ARCH in
  x86_64)  XRAY_ARCH="64"; CF_ARCH="amd64" ;;
  aarch64) XRAY_ARCH="arm64-v8a"; CF_ARCH="arm64" ;;
  *)       echo -e "${RED}Unsupported architecture: $ARCH${NC}"; exit 1 ;;
esac

echo -e "${YELLOW}[1/6] Installing Xray-core...${NC}"
XRAY_VERSION=$(curl -s https://api.github.com/repos/XTLS/Xray-core/releases/latest | grep -oP '"tag_name":\s*"\K[^"]+' | head -1)
curl -L -o /tmp/xray.zip "https://github.com/XTLS/Xray-core/releases/download/${XRAY_VERSION}/Xray-linux-${XRAY_ARCH}.zip" 2>/dev/null
cd /tmp && unzip -o xray.zip -d xray_tmp 2>/dev/null
cp xray_tmp/xray /usr/local/bin/xray
chmod +x /usr/local/bin/xray
rm -rf xray_tmp xray.zip
echo -e "${GREEN}  Xray $(/usr/local/bin/xray version 2>&1 | head -1) installed${NC}"

echo -e "${YELLOW}[2/6] Installing cloudflared...${NC}"
curl -L -o /usr/local/bin/cloudflared "https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-linux-${CF_ARCH}" 2>/dev/null
chmod +x /usr/local/bin/cloudflared
echo -e "${GREEN}  cloudflared $(cloudflared --version 2>&1 | head -1) installed${NC}"

echo -e "${YELLOW}[3/6] Generating credentials...${NC}"
UUID=$(/usr/local/bin/xray uuid)
KEYS=$(/usr/local/bin/xray x25519)
PRIVATE_KEY=$(echo "$KEYS" | grep "PrivateKey" | awk '{print $2}')
PUBLIC_KEY=$(echo "$KEYS" | grep "Password" | awk '{print $3}')
SHORT_ID=$(openssl rand -hex 8)

mkdir -p /etc/xray
cat > /etc/xray/.credentials << EOF
=== Xray Credentials (KEEP SECRET) ===
UUID:        $UUID
Private Key: $PRIVATE_KEY
Public Key:  $PUBLIC_KEY
Short ID:    $SHORT_ID
EOF
chmod 600 /etc/xray/.credentials

echo -e "${GREEN}  UUID: $UUID${NC}"
echo -e "${GREEN}  Public Key: $PUBLIC_KEY${NC}"

echo -e "${YELLOW}[4/6] Writing Xray config...${NC}"
cat > /etc/xray/config.json << EOF
{
  "log": { "loglevel": "warning" },
  "inbounds": [
    {
      "listen": "0.0.0.0",
      "port": 443,
      "protocol": "vless",
      "settings": {
        "clients": [{ "id": "$UUID", "flow": "xtls-rprx-vision" }],
        "decryption": "none"
      },
      "streamSettings": {
        "network": "tcp",
        "security": "reality",
        "realitySettings": {
          "show": false,
          "dest": "www.microsoft.com:443",
          "xver": 0,
          "serverNames": ["www.microsoft.com", "microsoft.com"],
          "privateKey": "$PRIVATE_KEY",
          "shortIds": ["$SHORT_ID"]
        }
      },
      "sniffing": { "enabled": true, "destOverride": ["http", "tls", "quic"] }
    },
    {
      "listen": "127.0.0.1",
      "port": 10000,
      "protocol": "vless",
      "settings": {
        "clients": [{ "id": "$UUID" }],
        "decryption": "none"
      },
      "streamSettings": {
        "network": "ws",
        "wsSettings": { "path": "/ws" }
      },
      "sniffing": { "enabled": true, "destOverride": ["http", "tls", "quic"] }
    }
  ],
  "outbounds": [
    { "protocol": "freedom", "tag": "direct" },
    { "protocol": "blackhole", "tag": "block" }
  ]
}
EOF
echo -e "${GREEN}  Config written to /etc/xray/config.json${NC}"

echo -e "${YELLOW}[5/6] Setting up systemd services...${NC}"
cat > /etc/systemd/system/xray.service << 'EOF'
[Unit]
Description=Xray Service
After=network.target nss-lookup.target

[Service]
Type=simple
ExecStart=/usr/local/bin/xray run -c /etc/xray/config.json
Restart=on-failure
RestartSec=5s
LimitNOFILE=infinity

[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload
systemctl enable xray
systemctl start xray
echo -e "${GREEN}  Xray service started${NC}"

echo -e "${YELLOW}[6/6] Cloudflare Tunnel setup${NC}"
echo ""
echo -e "${YELLOW}To complete setup, you need a Cloudflare Tunnel token.${NC}"
echo -e "${YELLOW}Steps:${NC}"
echo -e "  1. Go to Cloudflare Dashboard → Zero Trust → Networks → Tunnels"
echo -e "  2. Create a tunnel, copy the token"
echo -e "  3. Run: ${GREEN}cloudflared service install <YOUR_TOKEN>${NC}"
echo -e "  4. Configure public hostname in dashboard:"
echo -e "     - Service: ${GREEN}http://localhost:10000${NC}"
echo ""

read -p "Have you already configured the tunnel? (y/n): " TUNNEL_READY
if [ "$TUNNEL_READY" = "y" ] || [ "$TUNNEL_READY" = "Y" ]; then
  systemctl start cloudflared 2>/dev/null || true
fi

echo ""
echo -e "${GREEN}========================================${NC}"
echo -e "${GREEN}  Setup Complete!${NC}"
echo -e "${GREEN}========================================${NC}"
echo ""
echo -e "Credentials saved to: ${YELLOW}/etc/xray/.credentials${NC}"
echo ""
echo -e "${YELLOW}Subscription links:${NC}"
echo ""

# Generate links
HOST=$(cat /etc/xray/.credentials | grep "Public Key" | awk '{print $3}')

echo -e "${GREEN}VLESS+Reality (direct connection):${NC}"
echo "vless://${UUID}@<YOUR_SERVER_IP>:443?type=tcp&security=reality&sni=www.microsoft.com&fp=chrome&pbk=${PUBLIC_KEY}&sid=${SHORT_ID}&flow=xtls-rprx-vision#Xray-Reality"
echo ""
echo -e "${GREEN}VLESS+WebSocket (via Cloudflare Tunnel):${NC}"
echo "vless://${UUID}@<YOUR_DOMAIN>:443?type=ws&security=tls&sni=<YOUR_DOMAIN>&fp=chrome&path=/ws#Xray-CF-WS"
echo ""
echo -e "${YELLOW}Replace <YOUR_SERVER_IP> and <YOUR_DOMAIN> with actual values.${NC}"
