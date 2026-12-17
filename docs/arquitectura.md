# Arquitectura — Azure SOC-200 Lab

## 1. Objetivo y restricciones reales

Laboratorio de análisis defensivo y detección de ataques alineado al temario SOC-200/OSDA, ejecutado en una suscripción **Azure for Students** propia, con datos ficticios y sesiones cortas. El diseño se ajustó después de validar las restricciones reales de la suscripción.

| Restricción | Valor verificado | Implicancia de diseño |
|---|---|---|
| Suscripción | Azure for Students (`Enabled`) | Todo se paga con el crédito de $100 |
| Límite de gasto | `spendingLimit = On` en el perfil de facturación | El gasto queda limitado al crédito; no se debe pasar a pay-as-you-go, agregar método de pago ni desactivar el límite |
| Región | North Central US | La política `sys.regionrestriction` bloquea otras regiones (permite `mexicocentral`, `northcentralus`, `westus`, `brazilsouth`, `canadacentral`). North Central US tiene SKUs B-series x64 |
| Cuota regional | **6 vCPU** y cuenta **VMs desplegadas**, no solo encendidas | Máximo **3 VMs** de 2 vCPU desplegadas. No se puede tener una cuarta VM apagada |
| SKUs | `Standard_B2as_v2` (2 vCPU / 8 GB, x64) | Los SKUs `B2ps_v2`/`B2pls_v2` de la lista original resultaron **Arm64** y no aceptan imágenes x64 |
| Disco Windows | Imagen `2022-datacenter-g2` exige 127 GB | Se usa `2022-datacenter-smalldisk-g2`, que entra en 64 GB |
| Servicios gratis 12 meses | 750 h `B2pts_v2`/`B2ats_v2` (1 GB), 1.500 h IP pública, 15 GB egress | Las VMs de 1 GB no sirven para SIEM ni Windows; solo el SIEM tiene IP pública (730 h/mes) |
| Host local | Arch Linux + VirtualBox | Atacante, análisis y herramientas corren localmente: costo Azure $0 |
| Aprendizaje | Por fases, no 24/7 | Perfiles de sesión + apagado automático + `terraform destroy` |

Verificación de guardrails: `./scripts/lab-guardrails.sh`.

## 2. Diagrama

```mermaid
flowchart TB
  subgraph HOST["Host local (sin costo Azure)"]
    ADMIN["Analista / atacante<br/>az · Terraform · SSH jump · túneles<br/>curl · Hydra · run-command"]
    BROWSER["Navegador<br/>Kibana http://IP_SIEM:5601"]
  end

  subgraph AZ["Azure for Students · North Central US · rg-soc200-lab · VNet 10.20.0.0/16"]
    subgraph SNET_SIEM["snet-siem 10.20.10.0/24 · única IP pública"]
      SIEM["soc200-siem · 10.20.10.10<br/>Standard_B2as_v2 · 2 vCPU / 8 GB · 64 GB SSD<br/>Ubuntu 22.04<br/>Elasticsearch 8.19 + Kibana<br/>Apache2 + PHP + MariaDB (app vulnerable)<br/>SSH · auditd · Snort 2.9 · Filebeat"]
    end
    subgraph SNET_WIN["snet-win 10.20.20.0/24 · solo IP privada"]
      DC["soc200-dc · 10.20.20.10<br/>Standard_B2as_v2 · 2 vCPU / 8 GB<br/>Windows Server 2022 Datacenter<br/>AD DS lab.local · DNS · Sysmon · Winlogbeat"]
      WIN["soc200-win · 10.20.20.21<br/>Standard_B2as_v2 · 2 vCPU / 8 GB<br/>Windows Server 2022 Datacenter<br/>Sysmon · PowerShell logging · IIS · Winlogbeat + Filebeat"]
    end
  end

  ADMIN -- "SSH 22 · Kibana 5601 · HTTP 80<br/>solo desde admin_ip_cidr" --> SIEM
  BROWSER -- "5601" --> SIEM
  ADMIN == "SSH -J / túneles locales<br/>(WireGuard UDP 51820 reservado)" ==> SIEM
  SIEM -. "túneles / az vm run-command" .-> DC
  SIEM -. "túneles / az vm run-command" .-> WIN
  WIN -- "Winlogbeat: Security · Sysmon · PowerShell<br/>Filebeat: IIS logs" --> SIEM
  DC -- "Winlogbeat: AD DS · Kerberos · NTLM" --> SIEM
  WIN -- "SMB 445 · Kerberos 88 · LDAP 389 · RPC" --> DC
```

## 3. Direccionamiento y recursos

| Recurso | Nombre | Detalle |
|---|---|---|
| Resource group | `rg-soc200-lab` | Todo el lab vive aquí; `terraform destroy` lo elimina completo |
| VNet | `vnet-soc200` | `10.20.0.0/16` |
| Subred SIEM | `snet-siem` | `10.20.10.0/24` + NSG `nsg-soc200-siem` |
| Subred Windows | `snet-win` | `10.20.20.0/24` + NSG `nsg-soc200-win` |
| DNS del DC | NIC del DC | `10.20.20.10` |
| DNS del endpoint Windows | NIC `soc200-win` | `10.20.20.10` |
| VPN overlay (opcional) | WireGuard en `soc200-siem` | `10.99.0.0/24`; puerto UDP 51820 reservado en el NSG, bootstrap no automatizado |

### VMs y roles

| VM | Rol principal | Roles secundarios del curso | SKU | vCPU / RAM | Disco | SO |
|---|---|---|---|---|---|---|
| `soc200-siem` | SIEM, ingesta y detecciones | Objetivo Linux: Apache/PHP/MariaDB, SSH, auditd, Snort 2.9, Filebeat; gateway de acceso | `Standard_B2as_v2` | 2 / 8 GB | 64 GB SSD | Ubuntu 22.04 LTS |
| `soc200-dc` | Domain Controller `lab.local` | DNS, Kerberos/NTLM, auditoría de objetos, Sysmon, Winlogbeat | `Standard_B2as_v2` | 2 / 8 GB | 64 GB SSD | Windows Server 2022 Datacenter (smalldisk-g2) |
| `soc200-win` | Endpoint Windows y servidor IIS | PowerShell logging, Defender/AMSI, IIS + `cmd.aspx`, Winlogbeat + Filebeat | `Standard_B2as_v2` | 2 / 8 GB | 64 GB SSD | Windows Server 2022 Datacenter (smalldisk-g2) |

Solo `soc200-siem` tiene IP pública estática Standard; las VMs Windows solo tienen IP privada. El NSG del SIEM limita el origen a `admin_ip_cidr`; el NSG de `snet-win` solo permite tráfico desde `VirtualNetwork`.

### NSG (reglas de entrada)

| NSG | Regla | Puerto | Origen | Propósito |
|---|---|---|---|---|
| `nsg-soc200-siem` | Allow-SSH-Admin | TCP 22 | `admin_ip_cidr` | Administración |
| `nsg-soc200-siem` | Allow-Kibana-Admin | TCP 5601 | `admin_ip_cidr` | UI de Kibana |
| `nsg-soc200-siem` | Allow-Elastic-Admin | TCP 9200 | `admin_ip_cidr` | API de Elasticsearch |
| `nsg-soc200-siem` | Allow-HTTP-Admin | TCP 80 | `admin_ip_cidr` | Aplicación web vulnerable (Apache/PHP) |
| `nsg-soc200-siem` | Allow-WireGuard-Admin | UDP 51820 | `admin_ip_cidr` | Reservado para VPN del lab |
| `nsg-soc200-win` | Allow-RDP-VNet | TCP 3389 | `VirtualNetwork` | Administración / RDP |
| `nsg-soc200-win` | Allow-WinRM-VNet | TCP 5985-5986 | `VirtualNetwork` | Administración remota |
| `nsg-soc200-win` | Allow-HTTP-VNet | TCP 80 | `VirtualNetwork` | IIS y ataques web |

> Si la IP pública del analista cambia, actualizar `admin_ip_cidr` en `infra/terraform.tfvars` y ejecutar `./scripts/lab-apply.sh`.

## 4. Cobertura del temario SOC-200

Revisión hecha contra el PDF del curso (edición 2022). "Implementado" = ejecutado y con evidencia; "Diseñado" = componente previsto en la misma arquitectura, pendiente de ejecutar en la próxima sesión.

| Tema del PDF | Qué cubre | Cómo lo cubre el lab | Estado |
|---|---|---|---|
| 3. Attacker Methodology | Red, kill chain, MITRE ATT&CK | Red segmentada en dos subredes, atacante local, mapeo ATT&CK en reglas | Implementado (conceptual) |
| 4. Windows Endpoint Introduction | Procesos, registro, CMD/VBScript/PowerShell, COM/.NET, Event Log, Sysmon, PowerShell remoto | Sysmon 15.31 y auditoría avanzada en DC y WIN; PowerShell logging; eventos Security/System/PowerShell/Sysmon en Elastic | Implementado |
| 5. Windows Server Side Attacks | Fuerza bruta RDP, IIS, LFI, command injection, file upload, WordPress, binarios/WDEG | IIS + `cmd.aspx` de laboratorio en `soc200-win` (command injection real detectada); Hydra SSH en SIEM; WDEG/Defender activos | Parcial (IIS/cmd inyección y logs; falta LFI/upload/WordPress y Hydra RDP) |
| 6. Windows Client Side Attacks | Office, macros, Outlook, PowerShell module/script block/transcription, ofuscación | Script Block logging (4104) + PowerShell module/transcription configurados; comando encoded ejecutado y detectado; Office/macros pendiente | Parcial |
| 7. Windows Privilege Escalation | Enumeración, UAC bypass, creación de servicios, permisos, rutas sin comillas | Creación de servicio `LabSvc` ejecutada y detectada (7045); bypass UAC/permisos de servicio pendientes | Parcial |
| 8. Windows Persistence | Servicio, tareas programadas, DLL sideloading, Run keys, Winlogon Helper | Run key `LabUpdater` y tarea programada `LabUpdateTask` creadas y detectadas | Parcial |
| 9. Linux Endpoint Introduction | Daemons, syslog, rsyslog + journald, logs web, Python, Ansible, hunting de logins | Ubuntu con auditd, Apache logs, journald/syslog, Filebeat; usuarios de lab y parser Python/Ansible pendientes | Parcial |
| 10. Linux Server Side Attacks | SSH clave/contraseña, logins sospechosos, fuerza bruta (Hydra), command injection, SQLi | Hydra SSH exitoso (7 fallos + 1 aceptado en auth.log); command injection `;id` y SQLi bypass en `ping.php`/`login.php`; logs en Elastic | Implementado |
| 11. Linux Privilege Escalation | Usuarios, backdoor, SUID/GTFOBins, permisos débiles | Escalada local pendiente; auditd con reglas sobre `/etc/passwd`, `/etc/shadow`, `/etc/sudoers` | Diseñado |
| 12. Network Detections | IDS, reglas Snort, DGA, C2 (Empire), comunicaciones | Snort 2.9 instalado con reglas locales (ICMP, SQLi UNION, `ping.php`); 2 alertas reales enviadas a Elastic; DGA/Empire pendiente | Parcial |
| 13. Antivirus Alerts and Evasion | Defender, logs, AMSI, bypass | Defender/AMSI activos y logs configurados en Winlogbeat; bypass AMSI pendiente | Diseñado |
| 14. Network Evasion and Tunneling | Segmentación, iptables egress, egress busting, port forwarding, túneles | Túneles SSH utilizados para llegar a IIS; `iptables`, `netsh portproxy` y reglas de egress pendientes | Parcial |
| 15. Active Directory Enumeration | LDAP, PowerView, auditoría de objetos, honey tokens | Dominio `lab.local`, usuarios, `svc_sql`/`svc_web` con SPN, auditoría DS/objetos habilitada; PowerView y honey tokens pendientes | Parcial |
| 16. Windows Lateral Movement | Pass the Hash, fuerza bruta de dominio, Terminal Services, Pass the Ticket, Kerberoasting | Solicitud de ticket Kerberos a `svc_sql` ejecutada y detectada (4769); Pass the Hash/Pass the Ticket pendientes | Parcial |
| 17. Active Directory Persistence | Grupos de dominio, modificaciones de usuarios, Golden Tickets | `ana` agregada a `Tier1_Admins` y detectada (4728); Golden Ticket pendiente | Parcial |
| 18. SIEM Part One: Intro to ELK | Gestión de logs, Elasticsearch/Kibana/Beats, Elastic Agent/Fleet, OSQuery, KQL, reglas, timelines y cases | Elasticsearch 8.19 + Kibana single-node, Filebeat/Winlogbeat, 3 data views, 12 reglas KQL y 49 alertas generadas; Fleet/OSQuery pendientes | Implementado (sin Fleet/OSQuery) |
| 19. SIEM Part Two: Combining the Logs | Incidente de 4 fases: acceso web, movimiento lateral, persistencia/escalada, acciones en DC y dump de AD | Evidencia multi-etapa: IIS command injection, SQLi Snort, Hydra SSH, Run key, tarea programada, servicio, ticket Kerberos y cambio de grupo; dump de AD pendiente | Parcial |
| 20. Challenges | Ejercicios adicionales | Labs de refuerzo y tuning sobre los mismos componentes | Diseñado |

## 5. Telemetría implementada

| Origen | Fuente | Destino | Evidencia verificada |
|---|---|---|---|
| Windows (DC + WIN) | Security, System, Application, Sysmon, PowerShell, Defender, Directory Service, Windows Firewall | `soc200-windows-*` vía Winlogbeat 8.19.26 | 4104, 4720, 4698, 4728, 4769, 7045, Sysmon 1/13 |
| IIS (WIN) | `C:\inetpub\logs\LogFiles\W3SVC1\*.log` | `soc200-iis-*` vía Filebeat | requests a `cmd.aspx` con parámetros de comando |
| Linux (SIEM) | `auth.log`, `apache2/access.log`, `apache2/error.log`, `auditd/audit.log`, `snort.alert.fast` | `soc200-linux-*` vía Filebeat | Hydra SSH, `ping.php`, `/etc/shadow`, alertas Snort |
| SIEM | Detección Elasticsearch | `.alerts-security.alerts-*` | 49 alertas de 11 reglas |

Notas de implementación:
- Elasticsearch y Kibana corren sin `xpack.security` porque la VNet está aislada y solo `admin_ip_cidr` llega al SIEM. Por eso la UI de Elastic Security muestra "Detection engine permissions required"; las reglas se crearon por API (`/api/detection_engine/rules`) y las alertas se consultan en Discover sobre el data view `SOC200 Alerts` (`.alerts-security.alerts-*`). Habilitar seguridad es el siguiente paso para usar timelines/cases desde la UI.
- Snort corre en modo IDS sobre `eth0`; en Azure el checksum offload hace que las reglas con contenido no coincidan salvo con `-k none`, aplicado en `/etc/snort/snort.debian.conf`.
- El acceso a las VMs Windows sin IP pública se hizo con `az vm run-command` para configuración y con túneles SSH (`ssh -f -N -L 18081:10.20.20.21:80 socadmin@IP_SIEM`) para las pruebas web.

## 6. Limitaciones y equivalencias

- **3 VMs máximo (6 vCPU desplegadas).** El objetivo Linux se integró en el SIEM para no superar la cuota; no se puede tener SIEM + DC + WIN + Ubuntu separado.
- **Windows Server 2022** en lugar de Windows 10/Server 2019. Office/macros requieren instalar Office de evaluación o una VM Windows 10 local como alternativa.
- **Snort 2.9** (paquete Ubuntu) en lugar de Snort 3; sintaxis de reglas y flujo de alertas equivalentes para el laboratorio. Sin espejo de puertos: Snort ve el tráfico dirigido a/desde `soc200-siem`.
- **App PHP de laboratorio** (`ping.php`, `login.php`) en lugar de WordPress + plugin vulnerable; reproduce los mismos artefactos (access.log, ejecución de comandos, SQLi).
- **Elastic single-node de 8 GB** con heap de 2 GB y ML deshabilitado; suficiente para el volumen del lab.
- **Dominio y datos ficticios** (`lab.local`, `ana`, `bruno`, `carla`, `svc_sql`, `svc_web`).

## 7. Identidades y secretos

- Linux: clave SSH para `socadmin`; usuarios `ana`/`bruno` con contraseña para los labs (solo VNet/lab).
- Windows: `socadmin` + contraseña vía `TF_VAR_admin_password` (nunca en Git).
- `infra/terraform.tfstate` y `terraform.tfvars` están en `.gitignore`.

## 8. Ciclo de vida

```mermaid
stateDiagram-v2
  [*] --> Destruido
  Destruido --> DesplegadoApagado: ./scripts/lab-apply.sh
  DesplegadoApagado --> SesionActiva: ./scripts/lab-start.sh perfil
  SesionActiva --> DesplegadoApagado: ./scripts/lab-stop.sh (deallocate)
  SesionActiva --> DesplegadoApagado: apagado automático 23:30
  DesplegadoApagado --> Destruido: CONFIRM=YES ./scripts/lab-destroy.sh
```

| Estado | Qué existe | Costo aproximado |
|---|---|---|
| Destruido | Nada | $0 |
| Desplegado/apagado | 3 discos SSD, 1 IP pública, red, NSGs | ~$14.40/mes por discos + IP (730 h dentro de 1.500 h gratis) |
| Sesión `win` | SIEM + DC + WIN | $0.244/h + discos |
| Sesión `mixed` | SIEM + WIN | $0.1596/h + discos |
| Sesión `linux` / `siem` | SIEM (SIEM + objetivo Linux) | $0.0752/h + discos |

## 9. Protección contra cargos

- `spendingLimit = On` verificado en el perfil de facturación (2026-12-17). No pasar a pay-as-you-go, no agregar método de pago ni desactivar el límite.
- `./scripts/lab-guardrails.sh` muestra suscripción, `spendingLimit`, cuota regional y VMs encendidas.
- Perfiles validan 6 vCPU; `lab-stop.sh` hace `deallocate`; apagado automático diario 23:30; `lab-destroy.sh` elimina el resource group y los discos.
- Una sola IP pública evita cargos por IPv4 adicional.
- Alertas de presupuesto en el portal (avisan, no cortan).

## 10. Reproducibilidad

- `terraform init && terraform validate` funcionan sin crear recursos; el despliegue completo requiere una suscripción Azure con cuota y región permitidas.
- El repo no contiene secretos, state, tfvars ni evidencia cruda.
- La evidencia publicada usa outputs reales de ejecuciones propias; las IPs públicas se pueden enmascarar y las privadas del lab (`10.20.x.x`) se mantienen.
