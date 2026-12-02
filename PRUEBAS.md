# Informe de pruebas

Las seis comprobaciones se ejecutan **después** de levantar el escenario desde un clon nuevo con OpenTofu y Ansible. No se incluyen aquí las verificaciones comunes del despliegue, inventario, idempotencia ni funcionamiento general de la aplicación.

## Modificación 1: Docker y Portainer

**Qué demuestra:** Portainer está disponible y permite consultar el Stack de Guestbook que administra en Docker.

### 1.1. Portainer responde por HTTPS

- **Qué se comprueba:** que la API de Portainer está operativa.
- **Dónde:** Debian anfitrión, terminal.
- **Orden exacta:**

  ```bash
  curl -ksS -o /dev/null -w '%{http_code}\n' \
    https://192.168.101.24:9443/api/system/status
  ```

- **Resultado esperado:** `200`.

### 1.2. Portainer administra el Stack de Guestbook

- **Qué se comprueba:** que Portainer puede autenticar al administrador y consultar los Stacks que gestiona; el Stack `guestbook` fue creado por Ansible.
- **Dónde:** Debian anfitrión, terminal.
- **Orden exacta:**

  ```bash
  PASS=$(cat "$HOME/.local/share/proyecto1/credenciales/portainer-admin-password")
  JWT=$(curl -ksS -H 'Content-Type: application/json' \
    -d "$(printf '{\"Username\":\"admin\",\"Password\":\"%s\"}' "$PASS")" \
    https://192.168.101.24:9443/api/auth \
    | python3 -c 'import json,sys; print(json.load(sys.stdin)["jwt"])')
  curl -ksS -H "Authorization: Bearer $JWT" \
    https://192.168.101.24:9443/api/stacks \
    | python3 -c 'import json,sys; print("guestbook" if any(s["Name"] == "guestbook" for s in json.load(sys.stdin)) else "NO ENCONTRADO")'
  unset PASS JWT
  ```

- **Resultado esperado:** la última consulta muestra exactamente `guestbook`. No deben mostrarse la contraseña ni el token.

## Modificación 2: Traefik y protección del Dashboard

**Qué demuestra:** Traefik dirige las peticiones a la aplicación y restringe el acceso al Dashboard.

### 2.1. Traefik enruta las peticiones a Guestbook

- **Qué se comprueba:** que Traefik enruta las peticiones según el dominio solicitado, aceptando el de Guestbook y rechazando uno no configurado.
- **Dónde:** Debian anfitrión, terminal.
- **Orden exacta:**

  ```bash
  curl -sS -o /dev/null -w '%{http_code}\n' \
    --resolve guestbook.perico.test:80:192.168.101.24 \
    http://guestbook.perico.test/
  curl -sS -o /dev/null -w '%{http_code}\n' \
    -H 'Host: dominio-no-configurado.perico.test' \
    http://192.168.101.24/
  ```

- **Resultado esperado:** primera petición `200` y segunda petición `404`.

### 2.2. El Dashboard rechaza el acceso sin credenciales

- **Qué se comprueba:** que el middleware BasicAuth impide entrar al Dashboard sin autenticación.
- **Dónde:** Debian anfitrión, terminal.
- **Orden exacta:**

  ```bash
  curl -ksS -o /dev/null -w '%{http_code}\n' \
    --resolve portainer.perico.test:443:192.168.101.24 \
    https://portainer.perico.test/traefik/dashboard/
  ```

- **Resultado esperado:** `401` (acceso no autorizado).

## Modificación 3: balanceo de Guestbook, NFS y copias

**Qué demuestra:** el almacenamiento NFS permite generar copias y el balanceo mantiene Guestbook disponible cuando falla una réplica.

### 3.1. El cliente NFS guarda una copia de MariaDB

- **Qué se comprueba:** que el almacenamiento NFS está montado en `servidor_docker` y que el servicio de respaldo puede crear una copia en él, sin esperar al temporizador diario.
- **Dónde:** Debian anfitrión, desde el directorio `ansible/`.
- **Orden exacta:**

  ```bash
  ansible docker -b -m shell -a 'findmnt -no SOURCE /mnt/copias_nfs && systemctl start backup-mariadb.service && find /mnt/copias_nfs/copias -maxdepth 1 -type f -name "guestbook_*.sql.gz" | sort | tail -n 1'
  ```

- **Resultado esperado:** aparece `10.10.10.11:/srv/nfs/datos` y una ruta terminada en `guestbook_YYYYMMDD_HHMMSS.sql.gz`; el comando termina con `rc=0`.

### 3.2. Traefik reparte las peticiones y mantiene el servicio cuando falla una réplica

- **Qué se comprueba:** que ambas réplicas sirven tráfico y que Traefik deja de enviar peticiones a una réplica detenida gracias al *health check*.
- **Dónde:** Debian anfitrión, desde el directorio `ansible/`.
- **Orden exacta:**

  ```bash
  for n in $(seq 1 10); do
    curl -sS -o /dev/null -w '%{http_code}\n' \
      --resolve guestbook.perico.test:80:192.168.101.24 \
      "http://guestbook.perico.test/?prueba_examen_balanceo=$n"
  done

  ansible docker -b -m shell -a 'for c in guestbook-1 guestbook-2; do echo "$c:"; docker logs --since 5m "$c" 2>&1 | grep -c "prueba_examen_balanceo=" || true; done'

  ansible docker -b -a 'docker stop guestbook-1'

  # Comprobar la disponibilidad sin un sleep fijo.
  # curl reintenta automáticamente respuestas 502 mientras Traefik
  # termina de detectar la caída (máximo 15 segundos por petición).
  for n in $(seq 1 4); do
    curl -fsS --retry 8 --retry-delay 1 --retry-max-time 15 \
      --max-time 3 -o /dev/null -w '%{http_code}\n' \
      --resolve guestbook.perico.test:80:192.168.101.24 \
      "http://guestbook.perico.test/?prueba_examen_fallo=$n"
  done

  ansible docker -b -a 'docker start guestbook-1'
  ```

- **Resultado esperado:** las diez primeras peticiones devuelven `200`; los registros muestran peticiones atendidas por **ambos** contenedores (habitualmente cinco por cada uno). Al detener `guestbook-1`, las cuatro peticiones terminan con código `200`; `curl` puede reintentar internamente alguna respuesta transitoria `502` hasta que el *health check* detecte la caída (máximo 15 segundos por petición). Finalmente `guestbook-1` vuelve a iniciarse. La prueba falla si algún `curl` no consigue una respuesta correcta dentro del límite indicado.

---

**Capturas:** obtener una captura legible de la orden y la salida correspondiente a cada una de las seis comprobaciones. No incluir contraseñas ni tokens en las capturas.
