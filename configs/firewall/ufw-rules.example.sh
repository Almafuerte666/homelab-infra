#!/usr/bin/env bash
set -euo pipefail
LAN_SUBNET="${LAN_SUBNET:-10.10.10.0/24}"
SSH_PORT="${SSH_CUSTOM_PORT:-2222}"

sudo ufw default deny incoming
sudo ufw default allow outgoing
sudo ufw allow from "${LAN_SUBNET}" to any port "${SSH_PORT}" proto tcp comment "SSH LAN"
sudo ufw allow in on tailscale0 comment "Tailscale Mesh VPN"
sudo ufw allow from "${LAN_SUBNET}" to any port 53 comment "Pi-hole DNS LAN"
sudo ufw allow in on tailscale0 to any port 53 comment "Pi-hole DNS VPN"
sudo ufw allow 80/tcp comment "HTTP Reverse Proxy"
sudo ufw allow 443/tcp comment "HTTPS Reverse Proxy"
sudo ufw allow from "${LAN_SUBNET}" to any port 81 proto tcp comment "NPM Admin UI LAN"
sudo ufw allow from "${LAN_SUBNET}" to any port 139,445 proto tcp comment "Samba TCP LAN"
sudo ufw allow from "${LAN_SUBNET}" to any port 137,138 proto udp comment "Samba UDP LAN"
sudo ufw allow from "${LAN_SUBNET}" to any port 2049 proto tcp comment "NFS LAN"
sudo ufw allow from "${LAN_SUBNET}" to any port 4010 proto udp comment "Scream Audio LAN"
echo "[+] Reglas UFW cargadas."