#!/bin/bash
# RunPod passes the SSH public key in PUBLIC_KEY. Start sshd and stay alive.
if [ -n "${PUBLIC_KEY:-}" ]; then
  echo "$PUBLIC_KEY" >> /root/.ssh/authorized_keys
  chmod 600 /root/.ssh/authorized_keys
fi
ssh-keygen -A >/dev/null 2>&1
mkdir -p /workspace /run/sshd
/usr/sbin/sshd
echo "avatar-engine pod ready"
sleep infinity
