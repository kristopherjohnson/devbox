#!/usr/bin/env bash
set -euo pipefail

# If the container is being used as a DevContainer (or any non-SSH entrypoint),
# skip the SSH-specific setup and just run the requested command.
if [[ "${1:-}" != *sshd* ]]; then
	exec "$@"
fi

# Generate SSH host keys if they are missing.
if [[ ! -f /etc/ssh/ssh_host_ed25519_key ]]; then
	ssh-keygen -A
fi

# Ensure the dev user has a private .ssh directory.
mkdir -p /home/dev/.ssh
chmod 700 /home/dev/.ssh
chown dev:dev /home/dev/.ssh

AUTH_KEYS="/home/dev/.ssh/authorized_keys"

if [[ -s "$AUTH_KEYS" ]]; then
	# A key was mounted: disable password auth. Only fix permissions if the
	# mount is writable; read-only mounts are already protected by the mount.
	if [[ -w "$AUTH_KEYS" ]]; then
		chmod 600 "$AUTH_KEYS"
		chown dev:dev "$AUTH_KEYS"
	fi
	sed -i -E 's/^[#[:space:]]*PasswordAuthentication.*/PasswordAuthentication no/' /etc/ssh/sshd_config
	echo "devbox: using mounted SSH authorized_keys for dev user"
else
	# No key provided: generate a random password and enable password auth.
	PASSWORD=$(openssl rand -base64 48 | tr -dc 'A-Za-z0-9')
	PASSWORD=${PASSWORD:0:24}
	echo "dev:${PASSWORD}" | chpasswd
	sed -i -E 's/^[#[:space:]]*PasswordAuthentication.*/PasswordAuthentication yes/' /etc/ssh/sshd_config
	echo "devbox: dev user password: ${PASSWORD}"
fi

# Always disable root login over SSH.
sed -i -E 's/^[#[:space:]]*PermitRootLogin.*/PermitRootLogin no/' /etc/ssh/sshd_config

exec "$@"
