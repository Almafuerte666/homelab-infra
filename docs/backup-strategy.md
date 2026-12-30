# Estrategia de Respaldos Multi-Nodo y Recuperacion ante Desastres (3-2-1)

Arquitectura descentralizada de recoleccion y consolidacion disenada para garantizar la integridad de bases de datos transaccionales, configuraciones de infraestructura y recuperacion rapida (Bare-Metal / Container Restore).

## 1. Flujo de Ejecucion

1. **Extraccion en Node 2 (`scripts/backup_debian.sh`):**
   - Ejecucion programada via `cron`.
   - **Consistencia de Bases de Datos:** Volcado logico en caliente de MariaDB (`mariadb-dump`) y snapshot atomico en SQLite (`.backup`) para evitar corrupcion por archivos WAL activos.
   - **Filtrado inteligente:** Exclusion de librerias multimedia, descargas y caches de metadatos (`rsync --exclude`), empaquetando unicamente configuraciones, esquemas y dumps.
   - **Transporte cifrado:** Envio via `rsync` sobre tunel SSH hacia el area de staging de Node 1.

2. **Consolidacion Maestro en Node 1 (`scripts/backup_configs.sh`):**
   - Recolecta configuracion del host (`/etc/netplan`, `/etc/fstab`, `/etc/ssh/sshd_config`, `/etc/ufw`, inventario `dpkg` y `crontab`).
   - Empaqueta volumenes persistentes criticos de los +40 contenedores Docker.
   - Integra los paquetes entrantes de **Node 2** y estaciones cliente Linux en un unico archivo maestro (`HOMELAB_MASTER_BACKUP_YYYY-MM-DD_HHMM.tar.gz`).

3. **Replicacion Off-Site y Rotacion:**
   - Sincronizacion cifrada hacia Google Drive mediante `rclone` con fragmentacion optimizada (`--drive-chunk-size 64M`).
   - **Politica de retencion:** Mantiene las ultimas 3 copias maestras en almacenamiento local y las ultimas 2 copias en la nube, purgando automaticamente archivos obsoletos.
   - **Observabilidad del proceso:** Reporte inmediato via API de Telegram con tamano del paquete, estado de cada nodo y espacio disponible en disco.
