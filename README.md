# HomeLab Multi-Nodo: Infraestructura Linux, DevSecOps & Automatizacion

![Ubuntu Server](https://img.shields.io/badge/Ubuntu_Server-26.04-E95420?style=flat-square&logo=ubuntu&logoColor=white)
![Debian](https://img.shields.io/badge/Debian-13_Trixie-A81D33?style=flat-square&logo=debian&logoColor=white)
![Docker](https://img.shields.io/badge/Docker-Compose-2496ED?style=flat-square&logo=docker&logoColor=white)
![Tailscale](https://img.shields.io/badge/Tailscale-Mesh_VPN-242424?style=flat-square&logo=tailscale&logoColor=white)
![Prometheus](https://img.shields.io/badge/Observability-Prometheus_%2B_Grafana-E6522C?style=flat-square&logo=prometheus&logoColor=white)
![Security](https://img.shields.io/badge/Security-Hardened_%26_Sanitized-3fb950?style=flat-square)

> [!NOTE]
> Por seguridad, las direcciones IP, dominios internos y variables de entorno mostrados en este repositorio fueron sanitizados.

Arquitectura de infraestructura auto-alojada (*Self-Hosted*) distribuida en dos nodos Linux dedicados, orientada a alta disponibilidad de servicios, seguridad perimetral en profundidad (*Defense-in-Depth*), observabilidad en tiempo real y automatizacion de respaldos bajo estrategia 3-2-1.

---

## 1. Diagrama de Arquitectura

```mermaid
%%{init: {'theme': 'base', 'themeVariables': { 'darkMode': true, 'background': '#0d1117', 'primaryColor': '#161b22', 'primaryTextColor': '#e6edf3', 'primaryBorderColor': '#30363d', 'secondaryColor': '#0d1117', 'tertiaryColor': '#161b22', 'clusterBkg': '#11161d', 'clusterBorder': '#30363d', 'edgeLabelBackground': '#0d1117', 'lineColor': '#58a6ff', 'fontSize': '13px' }, 'flowchart': { 'nodeSpacing': 35, 'rankSpacing': 55, 'curve': 'basis' }}}%%
flowchart TB
    subgraph External["Acceso Remoto & Nube"]
        Admin["Workstations Admin<br/>(Windows / Arch / Mint)"]
        Tailscale["Tailscale Mesh VPN<br/>(100.64.0.0/24)"]
        GDrive["Google Drive<br/>(Off-Site Backup)"]
        Telegram["Telegram Bot API<br/>(Alertas & Telemetria)"]
    end

   subgraph LAN["Red Local Segmentada (10.10.10.0/24)"]
        subgraph Node1["Node 1: Compute, Core & Security (Ubuntu Server 26.04 - 10.10.10.10)"]
            Proxy["Nginx Proxy Manager (HTTPS *.lab / Root CA) + CrowdSec LAPI"]
            DNS["Pi-hole DNS Sinkhole"]
            Sec["Vaultwarden + Trivy CVE Scanner (on-demand)"]
            SockProxy["docker-socket-proxy (Read-Only)"]
            Obs["Prometheus + Grafana + Uptime Kuma + Beszel + Dozzle + Glances + node-exporter"]
            Apps["Portainer + Home Assistant + Nexdeck + Diun + Jellyfin + Scream/ttyd"]
            HubBackup["backup_configs.sh (Master Backup Hub)"]
        end

        subgraph Node2["Node 2: Storage, IT & On-Demand Media (Debian 13 Trixie - 10.10.10.20)"]
            Shares["Samba (SMB2/3)"]
            IT["GLPI + MariaDB + NetAlertX + Clipboard"]
            Agents["Portainer Agent + Dozzle Agent + Glances + node-exporter + docker-socket-proxy"]
            OnDemand["On-Demand: Stack *arr (incl. Jackett/Prowlarr) + qBittorrent + MeTube + Navidrome + RomM + PairDrop"]
            AgentBackup["backup_debian.sh (DB Dumps & Rsync)"]
        end
    end

    Admin <-->|WireGuard Cifrado| Tailscale
    Tailscale <--> Node1
    Tailscale <--> Node2
    Admin <-->|SSH ed25519 / PCM Audio| Node1
    Admin <-->|SMB| Shares

    Proxy --> Sec
    Proxy --> Obs
    Proxy --> Apps
    Proxy -->|Reverse Proxy| IT
    Proxy -->|Reverse Proxy| OnDemand
    Node1 -->|SMB Mount| Shares
    SockProxy -.->|API Restringida| Obs

    AgentBackup -->|SSH + Rsync| HubBackup
    HubBackup -->|Rclone Sync| GDrive
    HubBackup -->|Webhooks| Telegram

    classDef external fill:#1c2128,stroke:#58a6ff,stroke-width:1.5px,color:#e6edf3
    classDef security fill:#2b1d1d,stroke:#f85149,stroke-width:1.5px,color:#e6edf3
    classDef obs fill:#162432,stroke:#3fb950,stroke-width:1.5px,color:#e6edf3
    classDef backup fill:#2a2215,stroke:#d29922,stroke-width:1.5px,color:#e6edf3

    class Admin,Tailscale external
    class Proxy,DNS,Sec,SockProxy security
    class Obs,Agents,Telegram obs
    class GDrive,HubBackup,AgentBackup backup
```

---

## 2. Topologia de Hardware y Nodos

| Nodo                   | Sistema Operativo       | Especificaciones                                         | IP Estatica (LAN) | Rol Principal                                                                                                                                 |
| :--------------------- | :---------------------- | :------------------------------------------------------- | :---------------- | :-------------------------------------------------------------------------------------------------------------------------------------------- |
| **Node 1 (`compute`)** | Ubuntu Server 26.04 LTS | Dell OptiPlex 780 - Core 2 Duo - 8 GB RAM - SSD 480 GB   | `10.10.10.10`     | Orquestacion Docker (19 activos), Proxy Inverso (`*.lab` / Root CA), DNS, Seguridad IPS, Observabilidad, Domotica, Jellyfin y Hub de Backups. |
| **Node 2 (`storage`)** | Debian 13 "Trixie"      | Dell OptiPlex 780 - Core 2 Duo - 1 TB HDD (`/` + `/srv`) | `10.10.10.20`     | Servidor NAS (Samba), GLPI + MariaDB, NetAlertX, Clipboard, agentes de monitoreo y stacks *on-demand* (`*arr`, RomM, Navidrome, qBittorrent). |
| **Networking**         | Cisco SLM2008 + OpenWrt | Switch Administrable L2 + Enrutamiento Wi-Fi             | `10.10.10.1`      | Conmutacion Gigabit, aislamiento de trafico y resolucion DNS centralizada via Pi-hole.                                                        |

---

## 3. Stack Tecnologico por Dominio

### Redes, Proxy Inverso y Ciberseguridad
| Herramienta                       | Funcion en la Infraestructura                                                                                                              |
| :-------------------------------- | :----------------------------------------------------------------------------------------------------------------------------------------- |
| **Nginx Proxy Manager + Root CA** | Terminacion SSL/TLS con autoridad certificadora interna propia (`*.lab`) y enrutamiento inverso hacia servicios de ambos nodos.            |
| **CrowdSec (LAPI + Bouncer)**     | Motor IPS/IDS colaborativo que analiza logs de SSH y Proxy Inverso, con bouncer `nftables` en Node 2 reportando contra la LAPI de Node 1.  |
| **Pi-hole**                       | Servidor DNS local con bloqueo de rastreadores, telemetria y resolucion de dominios internos (`*.lab`).                                    |
| **docker-socket-proxy**           | Proxy de seguridad en ambos nodos que filtra peticiones al socket de Docker bajo el principio de menor privilegio (`POST=0`).              |
| **Trivy (`docker-audit`)**        | Escaneo periodico *(on-demand)* de vulnerabilidades (CVE) en imagenes Docker de ambos nodos con reporte HTML.                              |
| **Vaultwarden**                   | Gestor de credenciales auto-alojado compatible con clientes Bitwarden bajo TLS interno.                                                    |
| **Tailscale**                     | Red privada mallada (Mesh VPN sobre WireGuard) para administracion remota sin exposicion de puertos WAN.                                   |
| **NetAlertX**                     | Escaneo continuo de red LAN (ARP/Nmap) en Node 2 sin privilegios totales (`NET_ADMIN`/`NET_RAW`/`NET_BIND_SERVICE`), inventario y alertas. |

### Observabilidad, Logs y Gestion
| Herramienta                              | Funcion en la Infraestructura                                                                                                            |
| :--------------------------------------- | :--------------------------------------------------------------------------------------------------------------------------------------- |
| **Prometheus + Grafana + node-exporter** | Recoleccion y visualizacion de metricas de host y contenedores en ambos nodos.                                                           |
| **Beszel (Hub + Agent)**                 | Monitoreo centralizado multi-plataforma (Node 1, workstations Linux y Windows) de CPU, RAM, temperatura, disco y consumo por contenedor. |
| **Dozzle (Server + Agent)**              | Agregacion y visualizacion de logs en tiempo real multi-host (Node 1 y Node 2 unificados).                                               |
| **Portainer (CE + Agent)**               | Administracion centralizada de stacks y contenedores en ambos nodos.                                                                     |
| **Uptime Kuma**                          | Sondeo continuo de disponibilidad HTTP/TCP/DNS y alertas de caida de servicios.                                                          |
| **Glances & Telemetry UI**               | API REST y dashboard custom de metricas en tiempo real para servidor y workstation.                                                      |
| **Diun**                                 | Notificaciones automatizadas de nuevas versiones de imagenes Docker.                                                                     |
| **GLPI + MariaDB**                       | Gestion de inventario IT y mesa de ayuda desplegada en Node 2.                                                                           |

### Almacenamiento, Multimedia y Automatizacion
| Herramienta                     | Funcion en la Infraestructura                                                                                                                                                                 |
| :------------------------------ | :-------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Samba (SMB2/3)**              | Comparticion de almacenamiento centralizado (`/srv/datos` en Node 2, montado en Node 1 en `/mnt/debian-storage`) entre servidores y clientes.                                                 |
| **Jellyfin**                    | Servidor de streaming de video desplegado en Node 1 consumiendo biblioteca via montaje SMB.                                                                                                   |
| **Home Assistant & Nexdeck**    | Automatizacion domotica en red local y dashboard central de servicios.                                                                                                                        |
| **Clipboard**                   | Servicio web de portapapeles compartido en red local (Node 2).                                                                                                                                |
| **Scream + Shairport + ttyd**   | Centralizacion de audio PCM/AirPlay en red y acceso terminal web (`ttyd`).                                                                                                                    |
| **Stacks *on-demand* (Node 2)** | Stack `*arr` (`Prowlarr`, `Jackett` como indexador en Prowlarr, `Sonarr`, `Radarr`, `Lidarr`, `Bazarr`, `FlareSolverr`), `qBittorrent`, `MeTube`, `Navidrome`, `RomM + MariaDB` y `PairDrop`. |

---

## 4. Controles de Seguridad y Hardening Aplicados

- **Aislamiento de Privilegios:** Ningun servicio de monitoreo accede directamente a `/var/run/docker.sock` con permisos de escritura; las consultas pasan por `docker-socket-proxy`. `NetAlertX` opera sin `privileged: true`, usando unicamente las *capabilities* minimas necesarias.
- **Hardening SSH & Firewall (`UFW` + `DOCKER-USER`):** Acceso SSH restringido a llaves `ed25519` en puerto no estandar y filtrado perimetral con **UFW** (`default deny incoming`), complementado con reglas persistentes en la cadena `DOCKER-USER` para restringir puertos de agentes y APIs a la subred LAN e interfaz `tailscale0`.
- **TLS Interno con Root CA Propia:** Certificados firmados localmente con SANs para dominios `*.lab`, evitando advertencias de navegador y exposicion de servicios por IP:puerto.
- **Gestion de Secretos:** Separacion estricta entre definiciones declarativas (`compose/*.yml`) y variables sensibles (`.env` excluido via `.gitignore`).
- **Backups Consistentes y Verificables:** Dumps logicos en caliente para MariaDB (`mariadb-dump`) y snapshots atomicos para SQLite (`.backup`), consolidados y replicados fuera del sitio con rotacion automatizada.

---

## 5. Estructura del Repositorio

```text
homelab-infra/
|-- .env.example                    # Plantilla de variables de entorno y secretos
|-- .gitignore                      # Reglas de exclusion de credenciales, DBs y dumps
|-- README.md                       # Documentacion principal y arquitectura
|-- compose/
|   |-- node1-compute/              # Stacks Docker de Node 1 (Ubuntu Server)
|   |   |-- security-proxy.yml
|   |   |-- observability.yml
|   |   |-- vulnerability-audit.yml
|   |   `-- automation-apps.yml
|   `-- node2-storage/              # Stacks Docker de Node 2 (Debian 13)
|       |-- media-streaming.yml
|       |-- arr-stack.yml
|       `-- emulation-network.yml
|-- configs/                        # Plantillas saneadas de servicios base
|   |-- audio/scream.service.example
|   |-- firewall/ufw-rules.example.sh
|   `-- storage/smb.conf.example
|-- docs/                           # Guias tecnicas especializadas
|   |-- backup-strategy.md
|   `-- network-audio.md
`-- scripts/                        # Automatizacion operativa en Bash
    |-- backup_configs.sh
    `-- backup_debian.sh
```

---

## 6. Despliegue Rapido (Quickstart)

1. **Clonar el repositorio y preparar el entorno:**
   ```bash
   git clone https://github.com/Almafuerte666/homelab-infra.git
   cd homelab-infra
   cp .env.example .env
   nano .env
   ```

2. **Desplegar stacks en Node 1 (Compute & Security):**
   ```bash
   docker compose --env-file .env -f compose/node1-compute/security-proxy.yml up -d
   docker compose --env-file .env -f compose/node1-compute/observability.yml up -d
   docker compose --env-file .env -f compose/node1-compute/vulnerability-audit.yml up -d
   docker compose --env-file .env -f compose/node1-compute/automation-apps.yml up -d
   ```

3. **Desplegar stacks en Node 2 (Storage & Media):**
   ```bash
   docker compose --env-file .env -f compose/node2-storage/media-streaming.yml up -d
   docker compose --env-file .env -f compose/node2-storage/arr-stack.yml up -d
   docker compose --env-file .env -f compose/node2-storage/emulation-network.yml up -d
   ```
