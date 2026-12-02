
#!/usr/bin/env bash
set -euo pipefail
umask 077

BASE="$HOME/.local/share/proyecto1"
CERT="$BASE/certificados"
CRED="$BASE/credenciales"

mkdir -p "$CERT" "$CRED"
chmod 700 "$CERT" "$CRED"

# Crear la CA solo si no existe
if [[ ! -s "$CERT/ca.crt" || ! -s "$CERT/ca.key" ]]; then
  if [[ -e "$CERT/ca.crt" || -e "$CERT/ca.key" ]]; then
    echo "ERROR: la CA está incompleta" >&2
    exit 1
  fi

  openssl req -x509 -newkey rsa:3072 -nodes -sha256 -days 3650 \
    -keyout "$CERT/ca.key" -out "$CERT/ca.crt" \
    -subj '/C=ES/ST=Cadiz/L=Conil/O=ProyectoASIR/CN=CA Proyecto1' \
    -addext 'basicConstraints=critical,CA:TRUE' \
    -addext 'keyUsage=critical,keyCertSign,cRLSign' >/dev/null 2>&1

  echo "GENERADO: autoridad certificadora"
fi

# Certificado HTTPS de Portainer
if [[ ! -s "$CERT/portainer.crt" || ! -s "$CERT/portainer.key" ]]; then
  if [[ -e "$CERT/portainer.crt" || -e "$CERT/portainer.key" ]]; then
    echo "ERROR: certificado HTTPS incompleto" >&2
    exit 1
  fi

  openssl req -new -newkey rsa:3072 -nodes -sha256 \
    -keyout "$CERT/portainer.key" -out "$CERT/portainer.csr" \
    -subj '/C=ES/ST=Cadiz/L=Conil/O=ProyectoASIR/CN=portainer.perico.test' \
    >/dev/null 2>&1

  openssl x509 -req -sha256 -days 825 \
    -in "$CERT/portainer.csr" \
    -CA "$CERT/ca.crt" -CAkey "$CERT/ca.key" \
    -CAcreateserial -out "$CERT/portainer.crt" \
    -extfile <(printf 'subjectAltName=DNS:portainer.perico.test\nextendedKeyUsage=serverAuth\n') \
    >/dev/null 2>&1

  echo "GENERADO: certificado HTTPS"
fi

# Contraseña de Portainer
if [[ ! -s "$CRED/portainer-admin-password" ]]; then
  openssl rand -hex 24 | tr -d '\n' > "$CRED/portainer-admin-password"
  echo "GENERADO: contraseña de Portainer"
fi

# Credenciales del Dashboard con BCrypt
if [[ ! -s "$CRED/traefik-users" ]]; then
  if [[ ! -s "$CRED/dashboard-password" ]]; then
    openssl rand -hex 24 | tr -d '\n' > "$CRED/dashboard-password"
    echo "GENERADO: contraseña del Dashboard"
  fi

  htpasswd -niB -C 12 admin < "$CRED/dashboard-password" \
    > "$CRED/traefik-users"

  echo "GENERADO: usuarios del Dashboard"
fi

chmod 600 "$CERT/ca.key" "$CERT/portainer.key"
chmod 600 "$CRED/portainer-admin-password" "$CRED/traefik-users"

if [[ -f "$CRED/dashboard-password" ]]; then
  chmod 600 "$CRED/dashboard-password"
fi
