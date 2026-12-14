#!/bin/bash
# Save as: initial-setup.sh   (run as root: bash initial-setup.sh)
set -euo pipefail

USERNAME="user1"   # Change this
SSH_CONF=/etc/ssh/sshd_config.d/00-hardening.conf
FAIL2BAN_CONF=/etc/fail2ban/jail.local

[ "$EUID" -eq 0 ] || { echo "Run as root" >&2; exit 1; }
[ -s /root/.ssh/authorized_keys ] || { echo "Root has no SSH key" >&2; exit 1; }

# --- User ---
id "$USERNAME" &>/dev/null || adduser --disabled-password --gecos "" "$USERNAME"
usermod -aG sudo "$USERNAME"
[ "$(passwd -S "$USERNAME" | cut -d' ' -f2)" = "P" ] || passwd "$USERNAME"

# --- SSH key ---
GROUP="$(id -gn "$USERNAME")"
install -d -m 700 -o "$USERNAME" -g "$GROUP" "/home/$USERNAME/.ssh"
install -m 600 -o "$USERNAME" -g "$GROUP" /root/.ssh/authorized_keys "/home/$USERNAME/.ssh/authorized_keys"

# --- Firewall (OpenSSH means port 22) ---
apt update
apt install -y ca-certificates curl fail2ban

# Comment out as you are using service provider firewall 
# ufw allow OpenSSH
# ufw --force enable
cp ./jail.conf "$FAIL2BAN_CONF"
fail2ban-client -t
systemctl restart fail2ban

# --- Docker repository ---
install -m 0755 -d /etc/apt/keyrings
curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
chmod a+r /etc/apt/keyrings/docker.asc

tee /etc/apt/sources.list.d/docker.sources <<EOF
Types: deb
URIs: https://download.docker.com/linux/ubuntu
Suites: $(. /etc/os-release && echo "${UBUNTU_CODENAME:-$VERSION_CODENAME}")
Components: stable
Architectures: $(dpkg --print-architecture)
Signed-By: /etc/apt/keyrings/docker.asc
EOF

apt update
apt install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin \
    docker-compose-plugin docker-ce-rootless-extras uidmap dbus-user-session

# --- Rootless Docker ---
systemctl disable --now docker.service docker.socket
rm -f /var/run/docker.sock

USER_ID="$(id -u "$USERNAME")"
loginctl enable-linger "$USERNAME"        # keeps Docker running after logout
systemctl restart "user@$USER_ID.service" # restart, so it picks up new packages

# Run a command as the new user, inside their systemd session
as_user() (
    cd "/home/$USERNAME"
    runuser -u "$USERNAME" -- env \
        HOME="/home/$USERNAME" \
        XDG_RUNTIME_DIR="/run/user/$USER_ID" \
        DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$USER_ID/bus" \
        "$@"
)

as_user dockerd-rootless-setuptool.sh install
as_user systemctl --user enable --now docker.service
as_user systemctl --user is-active docker.service

setcap cap_net_bind_service=ep $(which rootlesskit) # expose privileged port
as_user systemctl --user restart docker.service


# --- SSH lockdown (last) ---
echo "AllowUsers $USERNAME" >> ./sshd.conf 
cp ./sshd.conf "SSH_CONF"

if sshd -t; then
    systemctl reload ssh
else
    rm "$SSH_CONF"
    echo "Bad config, removed $SSH_CONF" >&2
    exit 1
fi

echo "Setup complete! User: $USERNAME"
