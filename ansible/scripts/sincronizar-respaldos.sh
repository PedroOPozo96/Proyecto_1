#!/bin/bash
set -euo pipefail
umask 077

SERVIDOR="Pedro@192.168.101.24"
DESTINO="$HOME/.local/share/proyecto1/respaldos"

mkdir -p "$DESTINO"
chmod 700 "$DESTINO"

# Generar una copia actualizada de MariaDB
ssh -o BatchMode=yes "$SERVIDOR" \
  'sudo -n systemctl start backup-mariadb.service'

# Sincronizar los respaldos NFS al anfitrión
rsync -av \
  -e 'ssh -o BatchMode=yes -o StrictHostKeyChecking=yes' \
  --include='guestbook_*.sql.gz' \
  --exclude='*' \
  --rsync-path='sudo -n -u copias rsync' \
  "$SERVIDOR:/mnt/copias_nfs/copias/" \
  "$DESTINO/"

echo "Sincronización completada correctamente."
