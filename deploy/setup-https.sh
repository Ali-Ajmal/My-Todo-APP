#!/usr/bin/env bash
# One-time: get a Let's Encrypt certificate for the server's public IP and keep it renewed.
# Run on the EC2 instance AFTER setup-ec2.sh:   bash setup-https.sh <public-ip>
#
# Let's Encrypt IP certificates use the "shortlived" profile (~6 days), so renewal is
# automatic: certbot's systemd timer runs twice a day and renews when 3 days are left,
# then reloads Nginx.
set -euo pipefail

IP="${1:?usage: setup-https.sh <public-ip>}"
CERT_NAME=todo-app
WEBROOT=/var/www/letsencrypt
SITE=/etc/nginx/sites-available/todo-app

echo "==> Installing certbot (snap, latest version: IP certificates need certbot >= 5)"
sudo snap install --classic certbot
sudo ln -sf /snap/bin/certbot /usr/local/bin/certbot
sudo mkdir -p "$WEBROOT"

if ! sudo test -f "/etc/letsencrypt/live/$CERT_NAME/fullchain.pem"; then
  echo "==> Temporary HTTP-only Nginx site that answers the Let's Encrypt challenge"
  # The app keeps working meanwhile. The next deploy replaces this with the HTTPS config from the repo.
  sudo tee "$SITE" >/dev/null <<EOF
server {
    listen 80 default_server;
    listen [::]:80 default_server;
    location /.well-known/acme-challenge/ { root $WEBROOT; }
    location /api/      { proxy_pass http://127.0.0.1:5000; }
    location = /health  { proxy_pass http://127.0.0.1:5000/health; }
    location /          { proxy_pass http://127.0.0.1:8080; }
}
EOF
  sudo ln -sf "$SITE" /etc/nginx/sites-enabled/todo-app
  sudo rm -f /etc/nginx/sites-enabled/default
  sudo nginx -t && sudo systemctl reload nginx

  echo "==> Requesting certificate for $IP"
  sudo certbot certonly --webroot -w "$WEBROOT" \
    --ip-address "$IP" \
    --required-profile shortlived \
    --cert-name "$CERT_NAME" \
    --non-interactive --agree-tos --register-unsafely-without-email \
    --deploy-hook "systemctl reload nginx"
else
  echo "==> Certificate already exists, skipping issuance"
fi

echo "==> Renew when 3 days are left (certificate lifetime is ~6 days)"
CONF="/etc/letsencrypt/renewal/$CERT_NAME.conf"
if sudo grep -q '^renew_before_expiry' "$CONF"; then
  sudo sed -i 's/^renew_before_expiry.*/renew_before_expiry = 3 days/' "$CONF"
else
  sudo sed -i '1i renew_before_expiry = 3 days' "$CONF"
fi

echo "==> Testing renewal (dry run against Let's Encrypt staging)"
sudo certbot renew --cert-name "$CERT_NAME" --dry-run

echo
sudo certbot certificates --cert-name "$CERT_NAME"
echo "Done. Deploy the HTTPS Nginx config (push to main) to start serving https://$IP"


