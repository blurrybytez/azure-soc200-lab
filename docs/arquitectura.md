# Arquitectura — Azure SOC-200 Lab

## 1. Objetivo y restricciones

Laboratorio de análisis defensivo y detección de ataques alineado al temario SOC-200/OSDA, ejecutado en una suscripción **Azure for Students** propia, con datos ficticios y sesiones cortas. El diseño busca cubrir la mayor cantidad posible de módulos del curso manteniendo el gasto dentro del crédito de $100 y sin posibilidad de generar deuda.

| Restricción | Valor verificado | Implicancia de diseño |
|---|---|---|
| Suscripción | Azure for Students (`Enabled`) | Todo se paga con el crédito de $100 |
| Límite de gasto | `spendingLimit = On` en el perfil de facturación | El gasto queda limitado al crédito; no se debe pasar a pay-as-you-go, agregar método de pago ni desactivar el límite |
| Crédito | ~$100 | Sesiones cortas + `deallocate` + `destroy` al pausar |
| Región | West US 2 | SKUs B-series disponibles para esta cuenta |
| Cuota regional | **6 vCPU** | Máximo 3 VMs de 2 vCPU encendidas a la vez |
| Servicios gratis 12 meses | 750 h `B2pts_v2`/`B2ats_v2` (1 GB), 1.500 h IP pública, 15 GB egress | Las VMs de 1 GB no sirven para SIEM ni Windows; solo el SIEM tiene IP pública (730 h/mes, dentro de las 1.500 h gratis) |
| Host local | Arch Linux + VirtualBox | Atacante, análisis y herramientas corren localmente: costo Azure $0 |
| Aprendizaje | Por fases, no 24/7 | Perfiles de sesión + apagado automático + `terraform destroy` |

Verificación de guardrails: `./scripts/lab-guardrails.sh` (suscripción, `spendingLimit`, cuota y VMs encendidas).

## 2. Diagrama

```mermaid
flowchart TB
  subgraph HOST["Host local (sin costo Azure)"]
    ADMIN["Analista / atacante<br/>az · Terraform · Parrot/Kali VM o herramientas locales<br/>WireGuard client · nmap · hydra · sqlmap · Impacket · Metasploit"]
    BROWSER["Navegador<br/>Kibana http://10.20.10.10:5601 (por VPN)"]
  end

  subgraph AZ["Azure for Students · West US 2 · rg-soc200-lab · VNet 10.20.0.0/16"]
    subgraph SNET_SIEM["snet-siem 10.20.10.0/24 · única IP pública"]
      SIEM["soc200-siem · 10.20.10.10<br/>Standard_B2ps_v2 · 2 vCPU / 8 GB<br/>Ubuntu 22.04 · Elasticsearch + Kibana + Fleet<br/>Elastic Agent + OSQuery · WireGuard gateway<br/>NAT hacia la VNet del lab"]
    end
    subgraph SNET_WIN["snet-win 10.20.20.0/24 · solo IP privada"]
      DC["soc200-dc · 10.20.20.10<br/>Standard_B2ps_v2 · 2 vCPU / 8 GB<br/>Windows Server 2022 · AD DS lab.local<br/>DNS · auditoría · Elastic Agent"]
      WIN["soc200-win · 10.20.20.21<br/>Standard_B2ps_v2 · 2 vCPU / 8 GB<br/>Windows Server 2022 · Sysmon · PowerShell logging<br/>Defender/AMSI · IIS + PHP + WordPress · Office<br/>Elastic Agent + OSQuery"]
    end
    subgraph SNET_LINUX["snet-linux 10.20.30.0/24 · solo IP privada"]
      UB["soc200-ubuntu · 10.20.30.10<br/>Standard_B2pls_v2 · 2 vCPU / 4 GB<br/>Ubuntu 22.04 · Apache + PHP + MariaDB + WordPress<br/>SSH · auditd · Snort 3 · iptables<br/>Elastic Agent + OSQuery"]
    end
  end

  ADMIN -- "SSH 22 · Kibana 5601 · Elastic 9200<br/>solo desde admin_ip_cidr" --> SIEM
  ADMIN == "WireGuard UDP 51820<br/>túnel del lab (10.99.0.0/24)" ==> SIEM
  SIEM -. "tráfico del atacante hacia 10.20.x.x<br/>(NAT: origen 10.20.10.10)" .-> DC
  SIEM -. "tráfico del atacante hacia 10.20.x.x" .-> WIN
  SIEM -. "tráfico del atacante hacia 10.20.x.x" .-> UB
  BROWSER -- "5601 por VPN" --> SIEM
  ADMIN -. "ataques simulados: Hydra, sqlmap, Mimikatz, PowerView,<br/>Empire, Netcat, Invoke-Obfuscation, túneles SSH" .-> DC
  ADMIN -. "ataques simulados" .-> WIN
  ADMIN -. "ataques simulados" .-> UB
  WIN -- "Elastic Agent: Security · System · Sysmon · PowerShell<br/>IIS logs · Windows Firewall · OSQuery" --> SIEM
  DC -- "Elastic Agent: AD DS · Kerberos · NTLM · objeto · OSQuery" --> SIEM
  UB -- "Elastic Agent / Filebeat: auth.log · auditd · Apache<br/>Snort alert_fast · OSQuery" --> SIEM
  WIN -- "SMB 445 · Kerberos 88 · LDAP 389 · RPC · RDP" --> DC
  WIN -- "SMB / mysql 3306 / HTTP" --> UB
```

## 3. Direccionamiento y recursos

| Recurso | Nombre | Detalle |
|---|---|---|
| Resource group | `rg-soc200-lab` | Todo el lab vive aquí; `terraform destroy` lo elimina completo |
| VNet | `vnet-soc200` | `10.20.0.0/16` |
| Subred SIEM | `snet-siem` | `10.20.10.0/24` + NSG `nsg-soc200-siem` |
| Subred Windows | `snet-win` | `10.20.20.0/24` + NSG `nsg-soc200-win` |
| Subred Linux | `snet-linux` | `10.20.30.0/24` + NSG `nsg-soc200-linux` |
| DNS del DC | NIC del DC | `10.20.20.10` (se apunta a sí mismo) |
| DNS del endpoint Windows | NIC `soc200-win` | `10.20.20.10` |
| Red overlay VPN | WireGuard en `soc200-siem` | `10.99.0.0/24` (se configura en el bootstrap; no la crea Terraform) |

### VMs y roles

| VM | Rol principal | Roles secundarios del curso | SKU | vCPU / RAM | Disco | SO |
|---|---|---|---|---|---|---|
| `soc200-siem` | SIEM, ingesta, detecciones, timelines y cases | Fleet Server, Elastic Agent, OSQuery, Ansible | `Standard_B2ps_v2` | 2 / 8 GB | 64 GB SSD | Ubuntu 22.04 LTS |
| `soc200-dc` | Domain Controller `lab.local` | DNS, Kerberos/NTLM, auditoría de objetos, honey tokens | `Standard_B2ps_v2` | 2 / 8 GB | 64 GB SSD | Windows Server 2022 Desktop Experience |
| `soc200-win` | Endpoint Windows y servidor de aplicaciones | Sysmon, PowerShell logging, Defender/AMSI, IIS + WordPress, Office, `netsh portproxy`, PsExec target | `Standard_B2ps_v2` | 2 / 8 GB | 64 GB SSD | Windows Server 2022 Desktop Experience |
| `soc200-ubuntu` | Servidor Linux objetivo | Apache + WordPress, MariaDB, SSH, auditd, Snort 3, iptables, túneles | `Standard_B2pls_v2` | 2 / 4 GB | 32 GB SSD | Ubuntu 22.04 LTS |

Todas usan IP privada estática. **Solo `soc200-siem` tiene IP pública estática Standard**: por ahí entran SSH, Kibana y el túnel WireGuard del lab (UDP 51820). `soc200-dc`, `soc200-win` y `soc200-ubuntu` no tienen IP pública; se accede a ellas a través de la VPN del lab, que replica el modelo de conexión VPN del curso. El NSG del SIEM limita el origen a `admin_ip_cidr`; los NSG de las subredes privadas solo permiten tráfico desde la VNet (`VirtualNetwork`), que incluye el tráfico NAT-eado del túnel.

### NSG (reglas de entrada)

| NSG | Regla | Puerto | Origen | Propósito |
|---|---|---|---|---|
| `nsg-soc200-siem` | Allow-SSH-Admin | TCP 22 | `admin_ip_cidr` | Administración y configuración inicial de WireGuard |
| `nsg-soc200-siem` | Allow-Kibana-Admin | TCP 5601 | `admin_ip_cidr` | UI de Kibana (también accesible por VPN) |
| `nsg-soc200-siem` | Allow-Elastic-Admin | TCP 9200 | `admin_ip_cidr` | API de Elasticsearch (debug) |
| `nsg-soc200-siem` | Allow-WireGuard-Admin | UDP 51820 | `admin_ip_cidr` | Túnel VPN del lab |
| `nsg-soc200-win` | Allow-RDP-VNet | TCP 3389 | `VirtualNetwork` | Administración / fuerza bruta y RDP labs |
| `nsg-soc200-win` | Allow-WinRM-VNet | TCP 5985-5986 | `VirtualNetwork` | Administración remota |
| `nsg-soc200-win` | Allow-HTTP-VNet | TCP 80 | `VirtualNetwork` | IIS / WordPress y ataques web |
| `nsg-soc200-linux` | Allow-SSH-VNet | TCP 22 | `VirtualNetwork` | Administración / fuerza bruta SSH |
| `nsg-soc200-linux` | Allow-HTTP-VNet | TCP 80-443 | `VirtualNetwork` | Apache / WordPress y ataques web |

El tráfico **entre VMs de la VNet** y el que llega desde el túnel WireGuard (NAT-eado por el SIEM con origen `10.20.10.10`) queda permitido por `VirtualNetwork`: SMB, Kerberos, LDAP, RPC, MySQL (`3306`), HTTP interno, envío de logs al SIEM (`9200`, Fleet), túneles SSH y ataques simulados. Las VMs privadas no tienen IP pública, así que no son alcanzables desde Internet.

> Si tu IP pública cambia, actualizá `admin_ip_cidr` en `infra/terraform.tfvars` y ejecutá `./scripts/lab-apply.sh`.

### Acceso por VPN (bootstrap)

WireGuard se instala en `soc200-siem` durante el bootstrap: escucha en UDP 51820, asigna `10.99.0.1/24` al servidor, habilita IP forwarding y hace NAT (`MASQUERADE`) hacia `10.20.0.0/16`. El host local se conecta con su clave y puede alcanzar `10.20.10.10`, `10.20.20.10`, `10.20.20.21` y `10.20.30.10` como si estuviera dentro de la VNet. En los logs de las VMs el tráfico del atacante aparece con origen `10.20.10.10` (SIEM), salvo que se configure un SNAT con otra IP.

## 4. Cobertura del temario SOC-200

Revisión hecha contra el PDF del curso (edición 2022). Cada tema se cubre con al menos una VM del lab, telemetría real y una detección practicable.

| Tema del PDF | Qué cubre | Cómo lo cubre el lab | Evidencia / detección principal | Perfil |
|---|---|---|---|---|
| 3. Attacker Methodology | Red, DMZ, kill chain, MITRE ATT&CK | Segmentación en tres subredes, atacante local, mapeo ATT&CK de cada lab | Matriz técnica → evento → regla | todos |
| 4. Windows Endpoint Introduction | Procesos, registro, CMD/VBScript/PowerShell, COM/.NET, Event Log, Sysmon, PowerShell remoto | `soc200-win` y `soc200-dc` con Sysmon, auditoría avanzada y PowerShell logging; PowerShell remoto desde el host local | Eventos 4688, 4103/4104, Sysmon 1/3/7/13/22 | `win` |
| 5. Windows Server Side Attacks | SAM/autenticación, logins sospechosos, fuerza bruta RDP (Hydra), IIS, LFI, command injection, file upload, WordPress, binarios/WDEG | `soc200-win` con IIS + PHP + MariaDB + WordPress y plugin vulnerable; Hydra desde el host local; WDEG/Defender activos | 4624/4625/4740, IIS logs, Sysmon 1/11, Defender 1116/1117 | `win` |
| 6. Windows Client Side Attacks | Office, macros, Outlook, PowerShell module/script block/transcription logging, ofuscación (Invoke/Revoke-Obfuscation) | `soc200-win` con Microsoft Office (evaluación/trial) o VM Windows de evaluación local como alternativa; logging de PowerShell; herramientas de ofuscación en el host local | Sysmon 1 con parentesco Word/Outlook → PowerShell, 4104, transcripción | `win` |
| 7. Windows Privilege Escalation | Enumeración, UAC y bypass, creación de servicios, permisos de servicio, rutas sin comillas | `soc200-win` con usuarios locales y configuraciones de servicio vulnerables creadas durante los labs | Sysmon 13, 7045/4697, 4672, cambios de servicio | `win` |
| 8. Windows Persistence | Servicio, tareas programadas, DLL sideloading/hijacking, Run keys, Winlogon Helper | `soc200-win`: servicio y tarea programada, DLL en carpeta de aplicación, claves Run/Winlogon | 7045, 4698, Sysmon 13/11/7, 4657 | `win` |
| 9. Linux Endpoint Introduction | Daemons, syslog, rsyslog + journald, logs web, Python para análisis, Ansible, hunting de logins | `soc200-ubuntu`: auditd, journald/rsyslog, Apache access/error, scripts Python y Ansible (desde SIEM u host) | `auth.log`, auditd, Apache logs, scripts de parsing | `linux` |
| 10. Linux Server Side Attacks | SSH clave/contraseña, logins sospechosos, fuerza bruta (Hydra), command injection/Shellshock en logs, SQLi en WordPress | `soc200-ubuntu` con usuarios de laboratorio y auth por contraseña habilitada en bootstrap; Apache + WordPress con plugin vulnerable | `auth.log`, Apache access/error, auditd, respuestas anómalas | `linux` |
| 11. Linux Privilege Escalation | Ataque a usuarios, backdoor de usuario, programas del sistema (SUID/GTFOBins), permisos débiles | `soc200-ubuntu`: usuarios de prueba, SUID, cron, permisos débiles, escalada controlada | auditd, `auth.log`, ejecución de comandos, cambios de archivos sensibles | `linux` |
| 12. Network Detections | IDS, reglas Snort para vulnerabilidades conocidas y novedosas, DGA, C2 (Empire), comunicaciones de red | Snort 3 en `soc200-ubuntu` en modo IDS sobre su NIC; DGA/Empire/Netcat desde el host local; alertas `alert_fast` enviadas al SIEM | Snort `local.rules`, `alert_fast.txt` en Elastic, reglas de detección | `linux` / `mixed` |
| 13. Antivirus Alerts and Evasion | Defender (firmas, heurística, comportamiento), logs, AMSI, bypass de AMSI | `soc200-win` con Defender y AMSI activos; payloads de prueba y ofuscación desde el host local | Defender 1116/1117, 4104, Sysmon 7/10 sobre `amsi.dll` | `win` |
| 14. Network Evasion and Tunneling | Segmentación, filtrado de egress con iptables, egress busting, port forwarding y túneles | `soc200-ubuntu` con iptables y reglas Snort; `soc200-win` con `netsh portproxy` hacia MariaDB en Ubuntu; túneles SSH desde el host local | Snort (puertos no permitidos), Windows Firewall 2004/2008, conexiones anómalas | `mixed` |
| 15. Active Directory Enumeration | LDAP, PowerView, auditoría de acceso a objetos, honey tokens | Dominio `lab.local` en `soc200-dc` + `soc200-win` unido; cuentas, grupos, SPNs y objetos señuelo con SACL | 4662, 5136, 1644, eventos de señuelo | `win` |
| 16. Windows Lateral Movement | Pass the Hash (Mimikatz + PsExec), fuerza bruta de credenciales de dominio, Terminal Services, Pass the Ticket, Kerberoasting | `soc200-dc` + `soc200-win` + atacante local; cuentas de servicio con SPN; Mimikatz/PsExec desde el host o desde `soc200-win` | 4624 type 3/9/10, 4648, 4776, 4768/4769 (RC4 0x17), 4778/4779 | `win` |
| 17. Active Directory Persistence | Membresías de grupos de dominio, modificaciones de usuarios, Golden Tickets | `soc200-dc` con grupos privilegiados y auditoría; `krbtgt` para el lab de Golden Ticket | 4728/4732/4756, 4769 sin 4768 previo, anomalías de TGT | `win` |
| 18. SIEM Part One: Intro to ELK | Gestión de logs, Elasticsearch/Kibana/Logstash/Beats, Elastic Agent/Fleet, OSQuery, KQL, reglas, alertas, timelines y cases | `soc200-siem` con Elastic 8.x single-node, Fleet y agentes en las tres VMs; OSQuery integrado | Kibana Discover, reglas, alertas, timelines, cases | todos |
| 19. SIEM Part Two: Combining the Logs | Incidente de cuatro fases: acceso web inicial, movimiento lateral, persistencia/escalada, acciones en DC y dump de AD | Capstone adaptado: acceso inicial por IIS/WordPress, pivote a DC/servidor, persistencia y escalada, dump de `ntds.dit`/DCSync | Timeline en Elastic, reglas por fase, informe de incidente | `win` + `mixed` |
| 20. Challenges | Ejercicios adicionales de refuerzo | Labs extra con los mismos componentes (regencia de reglas, tuning, escenarios nuevos) | Labs documentados | según fase |

## 5. Telemetría (a construir en el bootstrap)

| Origen | Fuente | Destino | Qué responde |
|---|---|---|---|
| Endpoint Windows | Sysmon (1, 3, 7, 8, 10, 11, 13, 22, 25), Security log, PowerShell 4103/4104/transcripción, Defender 1116/1117, IIS logs, Windows Firewall | Elasticsearch vía Elastic Agent/Fleet | Ejecución, persistencia, ofuscación, AMSI, ataques web, reglas de firewall |
| DC | Security log, Directory Service (5136), Kerberos (4768/4769/4771), NTLM (4776), grupos (4728/4732/4756), 4662/4656/4663 | Elasticsearch vía Elastic Agent | Enumeración AD, Kerberoasting, Pass-the-Hash, Golden Ticket, DCSync |
| Ubuntu target | `auth.log`, `auditd`, `journald`, Apache access/error, Snort `alert_fast`, eventos del sistema | Elasticsearch vía Elastic Agent/Filebeat | Fuerza bruta SSH, escalada, web attacks, SQLi, alertas Snort |
| SIEM | Elastic Security (reglas, alertas, timelines, cases), OSQuery, Ansible | Kibana | Triage, correlación, timeline, informe |

Bootstrap sugerido (se ejecuta y documenta como labs, no está automatizado en Terraform):

- **SIEM:** Elasticsearch/Kibana/Fleet 8.x single-node con heap de 2 GB y ML deshabilitado para caber en 8 GB; `xpack.security` habilitado con credenciales de laboratorio. WireGuard + IP forwarding + NAT para el acceso del atacante a la VNet. Alternativa más liviana si el rendimiento no alcanza: Wazuh.
- **Windows:** Sysmon con config de SwiftOnSecurity u Olaf Hartong; Advanced Audit Policy; PowerShell Script Block/Module Logging y transcripción; IIS + PHP + MySQL/MariaDB + WordPress con plugin vulnerable; Office de evaluación/trial; Elastic Agent.
- **DC:** promover a controlador de dominio del bosque `lab.local`; usuarios, grupos, SPNs, cuentas de servicio y objetos señuelo; auditoría de Directory Service Access y SACL; Elastic Agent.
- **Ubuntu:** usuarios de laboratorio con contraseña débil para SSH; Apache + PHP + MariaDB + WordPress con plugin vulnerable; auditd con reglas; Snort 3 con `local.rules`; iptables; Elastic Agent.

## 6. Limitaciones y equivalencias

- **Windows Server 2022 en lugar de Windows 10/Server 2019.** Los eventos, rutas y técnicas del curso son equivalentes en su mayoría. Para Office, si no se puede instalar en Server 2022, se usa una VM Windows 10/11 de evaluación local en VirtualBox solo para ese lab.
- **Máximo 3 VMs encendidas (6 vCPU).** No se pueden tener a la vez SIEM + DC + endpoint Windows + Ubuntu. Los perfiles resuelven cada fase; el capstone se hace en dos tandas (`win` y `mixed`) en lugar de los 5 nodos del lab original.
- **Snort sin espejo de puertos.** En Azure no hay SPAN trivial; Snort 3 corre en `soc200-ubuntu` en modo IDS sobre su propia NIC, por lo que ve el tráfico dirigido a/desde esa VM. Para analizar tráfico entre otras VMs se usan logs de host, PCAPs copiados o una VM local adicional.
- **iptables en el objetivo Linux** en lugar de un router dedicado: alcanza para practicar filtrado de egress, reglas y detección de egress busting.
- **Elastic 8.x single-node** frente a la versión del curso: mismos conceptos (KQL, reglas, timelines, cases, OSQuery); cambian detalles de UI y configuración.
- **Dominio y datos ficticios** (`lab.local`): no se reproduce la infraestructura del lab oficial ni se usa material del curso como evidencia.

## 7. Identidades y secretos

- **Linux:** solo clave SSH (`admin_ssh_key`); sin contraseña para el usuario administrador. Los usuarios de laboratorio con contraseña se crean en el bootstrap.
- **Windows:** usuario `socadmin` y contraseña pasada por `TF_VAR_admin_password` (nunca en Git).
- **Estado de Terraform:** `infra/terraform.tfstate` contiene la contraseña de Windows y las IPs; está en `.gitignore`, igual que `infra/terraform.tfvars`.
- **Dominio del lab:** `lab.local`, usuarios ficticios (`ana`, `bruno`, `carla`, `svc_sql`, etc.). Nunca usar datos ni contraseñas reales.

## 8. Ciclo de vida y estados

```mermaid
stateDiagram-v2
  [*] --> Destruido
  Destruido --> DesplegadoApagado: ./scripts/lab-apply.sh (Terraform apply)
  DesplegadoApagado --> SesionActiva: ./scripts/lab-start.sh perfil
  SesionActiva --> DesplegadoApagado: ./scripts/lab-stop.sh (deallocate)
  SesionActiva --> DesplegadoApagado: apagado automático 23:30
  DesplegadoApagado --> Destruido: CONFIRM=YES ./scripts/lab-destroy.sh
```

| Estado | Qué existe | Qué se cobra (aprox.) |
|---|---|---|
| Destruido | Nada | $0 |
| Desplegado/apagado (deallocated) | Discos, 1 IP pública, red, NSGs | ~$16.80/mes por los 4 discos SSD + 1 IP pública (730 h/mes, cubierta por las 1.500 h gratis) |
| Sesión activa (`win`) | SIEM + DC + Windows | ~$0.22/h + discos |
| Sesión activa (`mixed`) | SIEM + Windows + Ubuntu | ~$0.18/h + discos |
| Sesión activa (`linux`) | SIEM + Ubuntu | ~$0.10/h + discos |

El **apagado automático** (`azurerm_dev_test_global_vm_shutdown_schedule`, 23:30 `SA Pacific Standard Time`) es una red de seguridad; el control real es `lab-stop.sh`, que ejecuta `az vm deallocate` (corta el cobro de cómputo; `az vm stop` NO lo hace).

Los scripts verifican que el perfil no supere `LAB_MAX_VCPUS` (6) antes de encender.

## 9. Protección contra cargos

- **Límite de gasto verificado:** el perfil de facturación de la suscripción tiene `spendingLimit = On` (consultado el 2026-12-17). Eso limita el gasto al crédito disponible. No pasar la suscripción a pay-as-you-go, no agregar método de pago y no desactivar el límite.
- **Chequeo automático:** `./scripts/lab-guardrails.sh` muestra suscripción, `spendingLimit`, cuota regional y VMs encendidas; avisa si el límite no está activo.
- **Tope de cómputo:** los perfiles impiden superar 6 vCPU (3 VMs de 2 vCPU).
- **Apagado:** `lab-stop.sh` hace `deallocate`; el apagado automático diario es respaldo.
- **Discos:** son el único gasto que sigue con el lab apagado; `CONFIRM=YES ./scripts/lab-destroy.sh` elimina el resource group completo.
- **Presupuesto:** configurar alertas en **Cost Management + Billing → Budgets** (ej. $25/mes, avisos al 50/80/100 %). Avisan, no cortan; el corte real es el spending limit y los scripts.
- **Sin servicios de pago fuera del crédito:** solo VMs, discos, 1 IP pública y red; nada de Bastion, VPN Gateway, discos Premium ni réplicas. Una sola IP pública evita el cargo por IPv4 extra una vez superadas las 1.500 h gratis.

## 10. Reproducibilidad

- `terraform init && terraform validate && terraform plan` funcionan sin crear recursos.
- Cualquiera con una suscripción Azure puede reproducir el lab cambiando `terraform.tfvars` (región, IP, prefijo, credenciales).
- El repo no contiene secretos, state, tfvars ni evidencia cruda.
- La evidencia publicada usa outputs reales de ejecuciones propias; las IPs públicas propias se pueden enmascarar y las privadas del lab (`10.20.x.x`) se mantienen para que las reglas sean legibles.
