# Centralizacion de Audio en Red y Visualizacion Espectral

Transporte de audio PCM sin compresion de baja latencia sobre LAN y VPN, combinado con recepcion AirPlay y visualizacion de espectro en tiempo real via navegador web.

## 1. Arquitectura del Flujo de Audio

```text
[Windows Workstation]  --> (Scream Virtual Audio) --+
[Linux Workstations]   --> (PipeWire/Pulse Sink)   --+--> [Node 1: Ubuntu Server] --> [Salida ALSA / Parlantes]
[iOS/Mac Clients]      --> (AirPlay / RAOP)        --+    (scream + shairport-sync)
                                                                 |
                                                                 +--> [CAVA + ttyd (Web UI :7682)]
```

## 2. Componentes del Servidor Receptor (Node 1)

- **Scream Receiver (`scream`):** Servicio `systemd` escuchando trafico unicast/multicast PCM en el puerto UDP `4010` con salida directa a ALSA.
- **Shairport-Sync:** Receptor compatible con AirPlay para streaming sin perdidas desde dispositivos moviles y clientes Unix.
- **Visualizador Web (CAVA + `ttyd`):** Captura el loopback de audio ALSA y renderiza el analizador de espectro en terminal publicado via WebSockets en el puerto `7682`.

## 3. Reglas de Firewall Aplicadas

```bash
sudo ufw allow from 10.10.10.0/24 to any port 4010 proto udp comment "Scream Audio LAN"
sudo ufw allow from 10.10.10.0/24 to any port 7682 proto tcp comment "CAVA Web Visualizer"
```
