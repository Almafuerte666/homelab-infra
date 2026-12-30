#!/usr/bin/env bash
# Orquestador Central de Respaldos - Node 1 (Ubuntu Server 26.04)
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ENV_FILE="${SCRIPT_DIR}/../.env"
[[ -f "${ENV_FILE}" ]] && source "${ENV_FILE}" || { echo "[!] Falta .env"; exit 1; }

FECHA=$(date +%Y-%m-%d_%H%M)
HOSTNAME_NODE=$(hostname)
BASE_BACKUPS="${BACKUP_BASE_DIR:-/srv/backups/homelab}"
DESTINO_TEMP="${BASE_BACKUPS}/staging/homelab_temp_${FECHA}"
ARCHIVO_MAESTRO="HOMELAB_MASTER_BACKUP_${FECHA}.tar.gz"
RUTA_MAESTRO="${BASE_BACKUPS}/${ARCHIVO_MAESTRO}"
USER_HOME="/home/${HOMELAB_USER:-sysadmin}"

enviar_telegram() {
    local mensaje="$1"
    if [[ -n "${TELEGRAM_BOT_TOKEN:-}" && -n "${TELEGRAM_CHAT_ID:-}" ]]; then
        curl -s -X POST "https://api.telegram.org/bot${TELEGRAM_BOT_TOKEN}/sendMessage" \
            -d chat_id="${TELEGRAM_CHAT_ID}" -d parse_mode="Markdown" -d text="${mensaje}" >/dev/null 2>&1 || true
    fi
}

rm -rf "${DESTINO_TEMP}"
mkdir -p "${DESTINO_TEMP}"/{node1_compute,node2_storage,workstations,system_info}

# 1. Sistema base y seguridad
cp -r /etc/netplan/*.yaml "${DESTINO_TEMP}/system_info/" 2>/dev/null || true
cp /etc/fstab /etc/hosts /etc/ssh/sshd_config "${DESTINO_TEMP}/system_info/" 2>/dev/null || true
dpkg --get-selections > "${DESTINO_TEMP}/system_info/apt_packages.txt" 2>/dev/null || true
crontab -l > "${DESTINO_TEMP}/system_info/cron_jobs.txt" 2>/dev/null || true
sudo cp -r /etc/ufw "${DESTINO_TEMP}/system_info/" 2>/dev/null || true

# 2. Configuraciones Docker
DOCKER_TARGET="${DESTINO_TEMP}/node1_compute/docker_configs"
mkdir -p "${DOCKER_TARGET}/volumes"
SERVICES=("pihole" "nginx-proxy-manager" "portainer" "crowdsec" "vaultwarden" "homeassistant" "uptime-kuma" "speedtest-tracker" "telemetria" "nexdeck" "threadfin" "scrutiny" "ntfy")
for srv in "${SERVICES[@]}"; do
    [[ -d "${HOMELAB_ROOT}/docker/${srv}" ]] && sudo rsync -a --exclude="*.log" --exclude="cache" --exclude=".cache" "${HOMELAB_ROOT}/docker/${srv}" "${DOCKER_TARGET}/" 2>/dev/null || true
done
[[ -d "/var/lib/docker/volumes/beszel_beszel_data/_data" ]] && sudo cp -r /var/lib/docker/volumes/beszel_beszel_data/_data "${DOCKER_TARGET}/volumes/beszel_hub" 2>/dev/null || true

# 3. Scripts y paquetes remotos (Node 2 y Workstations)
USER_TARGET="${DESTINO_TEMP}/node1_compute/user_data"
mkdir -p "${USER_TARGET}"
[[ -d "${USER_HOME}/.config/rclone" ]] && cp -r "${USER_HOME}/.config/rclone" "${USER_TARGET}/" 2>/dev/null || true
cp "${USER_HOME}"/*.sh "${USER_TARGET}/" 2>/dev/null || true
[[ -d "${BASE_BACKUPS}/node2_storage" ]] && cp -r "${BASE_BACKUPS}/node2_storage"/* "${DESTINO_TEMP}/node2_storage/" 2>/dev/null || true
[[ -d "${BASE_BACKUPS}/workstations" ]] && cp -r "${BASE_BACKUPS}/workstations"/* "${DESTINO_TEMP}/workstations/" 2>/dev/null || true
sudo chown -R "${HOMELAB_USER}:${HOMELAB_USER}" "${DESTINO_TEMP}"

# 4. Empaquetado y subida cifrada vía rclone
tar -czf "${RUTA_MAESTRO}" -C "${DESTINO_TEMP}" .
PESO_MAESTRO=$(du -h "${RUTA_MAESTRO}" | cut -f1)
rm -rf "${DESTINO_TEMP}"

if rclone copy --drive-chunk-size 64M --buffer-size 32M --retries 3 "${RUTA_MAESTRO}" "${RCLONE_REMOTE}/"; then
    rclone lsf --files-only --format "tp" --separator ";" "${RCLONE_REMOTE}/" | grep "HOMELAB_MASTER_BACKUP_" | sort | head -n -"${RETENTION_CLOUD_COUNT:-2}" | cut -d';' -f2 | while read -r old; do
        [[ -n "${old}" ]] && rclone deletefile "${RCLONE_REMOTE}/${old}"
    done
    ls -t "${BASE_BACKUPS}"/HOMELAB_MASTER_BACKUP_*.tar.gz 2>/dev/null | tail -n +4 | xargs -r rm -f
    enviar_telegram "*Backup Maestro Exitoso* (\`${HOSTNAME_NODE}\`) | Tamaño: \`${PESO_MAESTRO}\`"
else
    enviar_telegram "*ALERTA: Fallo en Backup Maestro* (\`${HOSTNAME_NODE}\`)"
    exit 1
fi