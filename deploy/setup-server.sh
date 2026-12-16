#!/bin/bash
# Prepares a fresh Ubuntu 24.04 server for the app. Run it once, as root, right
# after creating the server (GO_LIVE_GUIDE.md step 8):
#
#   ssh root@<server ip>
#   curl -fsSLO https://raw.githubusercontent.com/<org>/<repo>/main/deploy/setup-server.sh
#   less setup-server.sh          # read what it does first
#   bash setup-server.sh https://github.com/<org>/<repo>.git
#
# It is safe to run again. It:
#   - installs updates, and security updates from now on by themselves;
#   - opens only ports 22, 80 and 443 (443 for TCP and UDP) in the firewall;
#   - creates the user "air", copies root's SSH keys to it, then turns off
#     root login and password login;
#   - installs Docker, git, brotli, rclone, jq;
#   - adds 2 GB of swap (the web build and Postgres need headroom on 4 GB);
#   - clones the code into /opt/air, owned by "air";
#   - schedules the nightly backup and the quarterly restore test.
#
# Later, to let GitHub deploy (GO_LIVE_GUIDE.md step 11):
#   bash /opt/air/deploy/setup-server.sh --deploy-key 'ssh-ed25519 AAAA... github-deploy'
# That key can then only run deploy/ssh-gate.sh: upload, deploy, rollback, status.
set -euo pipefail

APP_USER=air
APP_DIR=/opt/air

[ "$(id -u)" = 0 ] || { echo "run as root (sudo bash $0 ...)" >&2; exit 1; }

add_deploy_key() {
  local key="$1" auth="/home/$APP_USER/.ssh/authorized_keys"
  grep -Eq '^ssh-(ed25519|rsa) [A-Za-z0-9+/=]+( .*)?$' <<<"$key" \
    || { echo "that does not look like an SSH public key" >&2; exit 1; }
  local body
  body="$(printf '%s' "$key" | awk '{print $2}')"
  if grep -qF "$body" "$auth" 2>/dev/null; then echo "deploy key already there"; return; fi
  printf 'command="%s/deploy/ssh-gate.sh",no-port-forwarding,no-X11-forwarding,no-agent-forwarding,no-pty %s\n' \
    "$APP_DIR" "$key" >> "$auth"
  echo "deploy key added: it can only upload, deploy, roll back and show status"
}

if [ "${1:-}" = "--deploy-key" ]; then
  [ -n "${2:-}" ] || { echo "usage: $0 --deploy-key '<public key>'" >&2; exit 1; }
  add_deploy_key "$2"
  exit 0
fi

REPO_URL="${1:-}"
[ -n "$REPO_URL" ] || { echo "usage: $0 <repository https url>" >&2; exit 1; }

echo "== updates"
export DEBIAN_FRONTEND=noninteractive
apt-get update -q
apt-get upgrade -yq
apt-get install -yq unattended-upgrades ufw git curl jq brotli rclone ca-certificates gnupg
dpkg-reconfigure -f noninteractive unattended-upgrades
timedatectl set-timezone UTC

echo "== firewall"
ufw default deny incoming
ufw default allow outgoing
ufw allow 22/tcp
ufw allow 80/tcp
ufw allow 443/tcp
ufw allow 443/udp
ufw --force enable
# Docker publishes ports past ufw; only the web server publishes any (80, 443),
# and the database and Redis stay inside Docker's own network.

echo "== user $APP_USER"
if ! id "$APP_USER" >/dev/null 2>&1; then
  adduser --disabled-password --gecos "" "$APP_USER"
fi
usermod -aG sudo "$APP_USER"
install -d -m 700 -o "$APP_USER" -g "$APP_USER" "/home/$APP_USER/.ssh"
touch "/home/$APP_USER/.ssh/authorized_keys"
if [ -s /root/.ssh/authorized_keys ]; then
  # Root's keys (added when the server was created) let you log in as air.
  while read -r line; do
    [ -n "$line" ] || continue
    grep -qxF "$line" "/home/$APP_USER/.ssh/authorized_keys" || echo "$line" >> "/home/$APP_USER/.ssh/authorized_keys"
  done < /root/.ssh/authorized_keys
fi
chown "$APP_USER:$APP_USER" "/home/$APP_USER/.ssh/authorized_keys"
chmod 600 "/home/$APP_USER/.ssh/authorized_keys"
# sudo without a password: air has no password (SSH keys only).
echo "$APP_USER ALL=(ALL) NOPASSWD:ALL" > /etc/sudoers.d/90-air
chmod 440 /etc/sudoers.d/90-air

echo "== SSH: keys only, no root"
if [ -s "/home/$APP_USER/.ssh/authorized_keys" ]; then
  cat > /etc/ssh/sshd_config.d/10-air.conf <<'EOF'
PermitRootLogin no
PasswordAuthentication no
KbdInteractiveAuthentication no
EOF
  systemctl reload ssh
else
  echo "!! $APP_USER has no SSH key yet: root and password login left as they are" >&2
fi

echo "== Docker"
if ! command -v docker >/dev/null 2>&1; then
  install -m 0755 -d /etc/apt/keyrings
  curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
  chmod a+r /etc/apt/keyrings/docker.asc
  # shellcheck disable=SC1091
  echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu $(. /etc/os-release && echo "$VERSION_CODENAME") stable" \
    > /etc/apt/sources.list.d/docker.list
  apt-get update -q
  apt-get install -yq docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
fi
usermod -aG docker "$APP_USER"
systemctl enable --now docker

echo "== swap"
if [ -z "$(swapon --show)" ]; then
  fallocate -l 2G /swapfile
  chmod 600 /swapfile
  mkswap /swapfile
  swapon /swapfile
  grep -q '^/swapfile' /etc/fstab || echo '/swapfile none swap sw 0 0' >> /etc/fstab
  sysctl -w vm.swappiness=10 >/dev/null
  echo 'vm.swappiness=10' > /etc/sysctl.d/90-swap.conf
fi

echo "== code in $APP_DIR"
if [ ! -d "$APP_DIR/.git" ]; then
  install -d -o "$APP_USER" -g "$APP_USER" "$APP_DIR"
  sudo -u "$APP_USER" git clone "$REPO_URL" "$APP_DIR"
fi
install -d -m 700 -o "$APP_USER" -g "$APP_USER" "$APP_DIR/backups"

echo "== schedules"
cat > /etc/cron.d/air <<EOF
# Nightly database copy to Backblaze at 01:00 UTC (03:00 or 04:00 in Israel).
0 1 * * * $APP_USER [ -f $APP_DIR/backup.env ] && $APP_DIR/deploy/backup.sh >> $APP_DIR/backups/backup.log 2>&1
# Restore test on the 2nd of January, April, July and October.
30 2 2 1,4,7,10 * $APP_USER [ -f $APP_DIR/backup.env ] && $APP_DIR/deploy/restore-test.sh >> $APP_DIR/backups/restore-test.log 2>&1
EOF
chmod 644 /etc/cron.d/air
cat > /etc/logrotate.d/air <<EOF
$APP_DIR/backups/*.log {
  monthly
  rotate 12
  compress
  missingok
  notifempty
}
EOF

cat <<EOF

Done. Next (GO_LIVE_GUIDE.md):
  1. Log in as $APP_USER from your computer:  ssh $APP_USER@<server ip>
     (root login is now off).
  2. Step 9: create $APP_DIR/.env.prod there, then the first deploy.
  3. Step 11: $APP_DIR/backup.env for the backups, and the GitHub deploy key.
EOF
