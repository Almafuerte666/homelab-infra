#!/usr/bin/env bash
# Agente de Dumps DB y Respaldo - Node 2 (Debian 13 "Trixie")
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ENV_FILE="${SCRIPT_DIR}/../.env"
[[ -f "${ENV_FILE}" ]] && source "${ENV_FILE}" || { echo "[!] Falta .env"; exit 1; }

DESTINO_SERVER="${HOMELAB_USER:-sysadmin}@${NODE1_COMPUTE_IP:-10.10.10.10}"
PUERTO_SERVER="${SSH_CUSTOM_PORT:-22}"
CARPETA_REMOTA="${BACKUP_BASE_DIR:-/srv/backups/homelab}/node2_storage"
FECHA=$(date +%Y-%m-%d_%H%M)
DESTINO_TEMP="${HOME}/staging_node2_backup"
ARCHIVO_TAR="backup_node2-storage_${FECHA}.tar.gz"

rm -rf "${DESTINO_TEMP}"
mkdir -p "${DESTINO_TEMP}"/{system,docker_configs,databases}

cp /etc/fstab /etc/hosts /etc/samba/smb.conf "${DESTINO_TEMP}/system/" 2>/dev/null || true
dpkg --get-selections > "${DESTINO_TEMP}/system/apt_packages.txt" 2>/dev/null || true
crontab -l > "${DESTINO_TEMP}/system/cron_jobs.txt" 2>/dev/null || true

# Dump consistente en caliente de MariaDB
if docker ps -a --format '{{.Names}}' | grep -q "^romm-db$"; then
    docker exec -e MYSQL_PWD="${MARIADB_ROOT_PASSWORD}" romm-db mariadb-dump -u root --all-databases > "${DESTINO_TEMP}/databases/romm_db.sql"
fi

# Snapshot atómico SQLite (.backup)
NETALERTX_DB="/srv/datos/docker-data/netalertx/data/db/app.db"
[[ -f "${NETALERTX_DB}" ]] && sudo sqlite3 "${NETALERTX_DB}" ".backup '${DESTINO_TEMP}/databases/netalertx_app.db'"

sudo rsync -a --exclude="*.log" --exclude="cache" --exclude="metadata" --exclude="resources" --exclude="transcodes" /srv/datos/docker/ "${DESTINO_TEMP}/docker_configs/stacks/" 2>/dev/null || true
sudo rsync -a --exclude="*.log" --exclude="cache" --exclude="downloads" --exclude="media" --exclude="netalertx/data/db/app.db*" /srv/datos/docker-data/ "${DESTINO_TEMP}/docker_configs/data/" 2>/dev/null || true
sudo chown -R "${HOMELAB_USER:-sysadmin}:${HOMELAB_USER:-sysadmin}" "${DESTINO_TEMP}"

tar -czf "${HOME}/${ARCHIVO_TAR}" -C "${DESTINO_TEMP}" .
ssh -p "${PUERTO_SERVER}" "${DESTINO_SERVER}" "mkdir -p ${CARPETA_REMOTA}"
rsync -az -e "ssh -p ${PUERTO_SERVER}" "${HOME}/${ARCHIVO_TAR}" "${DESTINO_SERVER}:${CARPETA_REMOTA}/"
rm -rf "${DESTINO_TEMP}" "${HOME}/${ARCHIVO_TAR}"