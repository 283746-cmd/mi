#!/bin/bash
exec > /tmp/lvshuai-deploy.log 2>&1
set -x
echo "=== start $(date) ==="
cat /etc/os-release | head -3
node -v || true
ls /www/server/ || true
ls /www/server/nginx/sbin/ 2>/dev/null || true
which nginx || true

# Node 24 via NodeSource (rpm)
if ! node -v 2>/dev/null | grep -qE '^v(2[2-9]|[3-9][0-9])'; then
  curl -fsSL https://rpm.nodesource.com/setup_24.x | bash -
  dnf install -y nodejs || yum install -y nodejs
fi
node -v

# App
mkdir -p /opt/lvshuai
cd /tmp
curl -fsSL -o lvshuai.b64 'https://raw.githubusercontent.com/283746-cmd/mi/lvshuai-deploy/lvshuai.b64' && base64 -d lvshuai.b64 > lvshuai.zip
command -v unzip || dnf install -y unzip || yum install -y unzip
unzip -o lvshuai.zip -d /opt/lvshuai
ls -la /opt/lvshuai

# systemd service
NODE_BIN=$(command -v node)
cat > /etc/systemd/system/lvshuai.service <<EOF
[Unit]
Description=lvshuai
After=network.target
[Service]
WorkingDirectory=/opt/lvshuai
Environment=PORT=3000 HOST=127.0.0.1 DB_PATH=/opt/lvshuai/data.db
Environment=ADMIN_USERNAME=admin ADMIN_PASSWORD=Lvshuai2026Temp
ExecStart=$NODE_BIN server.js
Restart=always
[Install]
WantedBy=multi-user.target
EOF
systemctl daemon-reload
systemctl enable --now lvshuai
sleep 2
curl -s http://127.0.0.1:3000/api/health; echo

# Nginx: prefer Baota nginx vhost dir, else system nginx
NGINX_BIN=""
VHOST_DIR=""
if [ -x /www/server/nginx/sbin/nginx ]; then
  NGINX_BIN=/www/server/nginx/sbin/nginx
  VHOST_DIR=/www/server/panel/vhost/nginx
elif command -v nginx >/dev/null; then
  NGINX_BIN=$(command -v nginx)
  VHOST_DIR=/etc/nginx/conf.d
else
  dnf install -y nginx || yum install -y nginx
  NGINX_BIN=$(command -v nginx)
  VHOST_DIR=/etc/nginx/conf.d
  systemctl enable --now nginx || true
fi
mkdir -p "$VHOST_DIR"
cat > "$VHOST_DIR/lvshuai.bond.conf" <<'EOF'
server {
    listen 80;
    server_name lvshuai.bond www.lvshuai.bond 119.28.81.252;
    client_max_body_size 20m;
    location / {
        proxy_pass http://127.0.0.1:3000;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
    }
}
EOF
$NGINX_BIN -t && ($NGINX_BIN -s reload || systemctl reload nginx || systemctl restart nginx || $NGINX_BIN)
sleep 1
curl -s http://127.0.0.1/api/health; echo
curl -s -o /dev/null -w 'landing %{http_code}\n' http://127.0.0.1/
systemctl status lvshuai --no-pager | head -8
echo "=== done $(date) ==="
