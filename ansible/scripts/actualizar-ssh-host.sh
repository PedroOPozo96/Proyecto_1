
#!/bin/bash
set -euo pipefail

SERVIDOR="192.168.101.24"
KNOWN_HOSTS="$HOME/.ssh/known_hosts"

mkdir -p "$HOME/.ssh"
chmod 700 "$HOME/.ssh"
touch "$KNOWN_HOSTS"
chmod 600 "$KNOWN_HOSTS"

NUEVA=$(ssh-keyscan -T 5 -t ed25519 "$SERVIDOR" 2>/dev/null |
  awk '$2 == "ssh-ed25519" {print $1, $2, $3; exit}')

if [ -z "$NUEVA" ]; then
  echo "ERROR: no se pudo obtener la clave SSH del servidor"
  exit 1
fi

CLAVE_NUEVA=$(echo "$NUEVA" | awk '{print $2, $3}')

CLAVE_ACTUAL=$(ssh-keygen -F "$SERVIDOR" -f "$KNOWN_HOSTS" 2>/dev/null |
  awk '$2 == "ssh-ed25519" {print $2, $3; exit}' || true)

if [ "$CLAVE_NUEVA" != "$CLAVE_ACTUAL" ]; then
  ssh-keygen -R "$SERVIDOR" -f "$KNOWN_HOSTS" >/dev/null 2>&1 || true
  echo "$NUEVA" >> "$KNOWN_HOSTS"
  echo "ACTUALIZADA: clave SSH de servidor_docker"
fi
