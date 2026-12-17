# Arquitectura — Azure SOC-200 Lab

## 1. Objetivo y restricciones

El lab sirve para estudiar análisis defensivo y detección de ataques (alineado al temario SOC-200/OSDA) y para producir evidencia real: outputs, reglas de detección, timelines e informes de incidente. No es una certificación ni un entorno de producción.

Restricciones reales de la cuenta:

| Restricción | Valor | Implicancia de diseño |
|---|---|---|
| Suscripción | Azure for Students (`$100` de crédito) | Todo debe caber en el crédito; nada encendido 24/7 |
| Región | West US 2 | Única región práctica con SKUs B-series para esta cuenta |
| Cuota regional | **6 vCPU** | Máximo 3 VMs de 2 vCPU encendidas simultáneamente |
| Crédito | ~$100 | Sesiones cortas + `deallocate` + `destroy` al pausar |
| Servicios gratis 12 meses | 750 h `B2pts_v2`/`B2ats_v2` (1 GB), 1.500 h IP pública, 15 GB egress | Las VMs gratis de 1 GB no sirven para SIEM ni Windows; se usan IPs y egress |
| Host local | Arch Linux, 21 GB RAM, VirtualBox | Atacante y análisis corren localmente: costo Azure cero |
| Aprendizaje | Por fases, no 24/7 | Perfiles de sesión + apagado automático + `terraform destroy` |

## 2. Diagrama

```mermaid
flowchart TB
  subgraph HOST["Host local Arch Linux (sin costo Azure)"]
    ADMIN["Analista / atacante<br/>az CLI · Terraform · curl · jq · xfreerdp<br/>herramientas Kali/Atomic Red Team"]
    BROWSER["Navegador<br/>Kibana http://IP_SIEM:5601"]
  end

  subgraph AZ["Azure for Students · West US 2 · rg-soc200-lab · VNet 10.20.0.0/16"]
    subgraph SNET_SIEM["snet-siem 10.20.10.0/24"]
      SIEM["soc200-siem · 10.20.10.10<br/>Standard_B2ps_v2 · 2 vCPU / 8 GB<br/>Ubuntu 22.04 · Elastic Stack 8.x"]
    end
    subgraph SNET_WIN["snet-win 10.20.20.0/24"]
      DC["soc200-dc · 10.20.20.10<br/>Standard_B2ps_v2 · 2 vCPU / 8 GB<br/>Windows Server 2022 · AD DS lab.local"]
      WIN["soc200-win · 10.20.20.21<br/>Standard_B2ps_v2 · 2 vCPU / 8 GB<br/>Windows Server 2022 · Sysmon · auditoría"]
    end
    subgraph SNET_LINUX["snet-linux 10.20.30.0/24"]
      UB["soc200-ubuntu · 10.20.30.10<br/>Standard_B2pls_v2 · 2 vCPU / 4 GB<br/>Ubuntu 22.04 · auditd · nginx · app web"]
    end
  end

  ADMIN -- "SSH 22 / Kibana 5601<br/>solo desde admin_ip_cidr" --> SIEM
  BROWSER -- "5601" --> SIEM
  ADMIN -- "RDP 3389 / WinRM 5985" --> DC
  ADMIN -- "RDP 3389 / WinRM 5985" --> WIN
  ADMIN -- "SSH 22 / HTTP 80-443" --> UB
  ADMIN -. "ataques simulados (SMB, Kerberos, LDAP, Hydra, Impacket...)" .-> DC
  ADMIN -. "ataques simulados" .-> WIN
  ADMIN -. "ataques simulados" .-> UB
  WIN -- "Winlogbeat / Elastic Agent<br/>Security · System · Sysmon · PowerShell" --> SIEM
  DC -- "Winlogbeat / Elastic Agent<br/>AD DS · Kerberos · objeto" --> SIEM
  UB -- "Filebeat / Auditbeat / rsyslog<br/>auth.log · auditd · nginx" --> SIEM
  WIN -- "SMB 445 · Kerberos 88 · LDAP 389 · RPC" --> DC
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

### VMs

| VM | Rol | SKU | vCPU / RAM | Disco | SO | Perfil(es) |
|---|---|---|---|---|---|---|
| `soc200-siem` | SIEM, ingesta y detecciones | `Standard_B2ps_v2` | 2 / 8 GB | 64 GB StandardSSD | Ubuntu 22.04 LTS | todos menos `dc`/`ubuntu` |
| `soc200-dc` | Domain Controller `lab.local` | `Standard_B2ps_v2` | 2 / 8 GB | 64 GB StandardSSD | Windows Server 2022 (Desktop Experience) | `win`, `dc` |
| `soc200-win` | Endpoint Windows (Sysmon, auditoría, AMSI) | `Standard_B2ps_v2` | 2 / 8 GB | 64 GB StandardSSD | Windows Server 2022 (Desktop Experience) | `win` |
| `soc200-ubuntu` | Servidor Linux objetivo (SSH, nginx, auditd) | `Standard_B2pls_v2` | 2 / 4 GB | 32 GB StandardSSD | Ubuntu 22.04 LTS | `linux`, `ubuntu` |

Todas usan IP privada estática e IP pública estática Standard. La IP pública es necesaria para administrar desde el host local; el NSG limita el origen a `admin_ip_cidr`.

### NSG (reglas de entrada)

| NSG | Regla | Puerto | Origen | Propósito |
|---|---|---|---|---|
| `nsg-soc200-siem` | Allow-SSH-Admin | TCP 22 | `admin_ip_cidr` | Administración |
| `nsg-soc200-siem` | Allow-Kibana-Admin | TCP 5601 | `admin_ip_cidr` | UI de Kibana |
| `nsg-soc200-siem` | Allow-Elastic-Admin | TCP 9200 | `admin_ip_cidr` | API de Elasticsearch (debug) |
| `nsg-soc200-win` | Allow-RDP-Admin | TCP 3389 | `admin_ip_cidr` | Administración |
| `nsg-soc200-win` | Allow-WinRM-Admin | TCP 5985-5986 | `admin_ip_cidr` | Administración remota |
| `nsg-soc200-linux` | Allow-SSH-Admin | TCP 22 | `admin_ip_cidr` | Administración |
| `nsg-soc200-linux` | Allow-HTTP-Admin | TCP 80-443 | `admin_ip_cidr` | Aplicación web vulnerable del lab |

El tráfico **entre VMs de la VNet** queda permitido por la regla por defecto `AllowVnetInBound`; eso habilita SMB, Kerberos, LDAP, RPC, HTTP interno y envío de logs al SIEM. Todo lo demás desde Internet cae en `DenyAllInBound`.

> Si tu IP pública cambia, actualizá `admin_ip_cidr` en `infra/terraform.tfvars` y ejecutá `./scripts/lab-apply.sh`.

## 4. Flujo de telemetría (a construir en las fases 1–2)

| Origen | Fuente | Destino | Qué responde |
|---|---|---|---|
| Endpoint Windows | Sysmon (1, 3, 7, 8, 10, 11, 13, 22, 25), Security log, PowerShell 4103/4104, Defender 1116/1117 | Elasticsearch (`soc200-siem:9200`) | Ejecución, persistencia, ofuscación, AMSI |
| DC | Security log, Directory Service (5136), Kerberos (4768/4769/4771), NTLM (4776), grupos (4728/4732/4756), 4662 | Elasticsearch | Enumeración AD, Kerberoasting, Pass-the-Hash, Golden Ticket |
| Ubuntu target | `auth.log`, `auditd`, `journald`, nginx access/error | Elasticsearch | Fuerza bruta, escalada, web attacks, LPE |
| SIEM | Elastic Security (reglas, alertas, timelines, cases) | Kibana | Detección, triage, timeline, informe |

Instalación sugerida (se ejecuta y documenta como labs, no está automatizada en Terraform):

- **SIEM:** Docker + Elasticsearch/Kibana 8.x single-node (`xpack.security.enabled=false` en esta VNet aislada) o Wazuh si preferís 4 GB. Con 8 GB, Elasticsearch con heap de 2 GB y Kibana alcanza para el volumen del lab.
- **Windows:** Sysmon con config de SwiftOnSecurity u Olaf Hartong, Advanced Audit Policy, PowerShell Script Block/Module Logging y Transcripción; agente Winlogbeat o Elastic Agent.
- **DC:** promover a controlador de dominio del bosque `lab.local`, crear usuarios y grupos ficticios, habilitar auditoría de Directory Service Access y SACL en objetos señuelo.
- **Ubuntu:** `auditd` con reglas de identidad/permisos, nginx + una app deliberadamente vulnerable (DVWA o Juice Shop) solo accesible desde la VNet o `admin_ip_cidr`.

## 5. Identidades y secretos

- **Linux:** solo clave SSH (`admin_ssh_key`); sin contraseña.
- **Windows:** usuario `socadmin` y contraseña pasada por `TF_VAR_admin_password` (nunca en Git).
- **Estado de Terraform:** `infra/terraform.tfstate` contiene la contraseña de Windows y las IPs; está en `.gitignore`, igual que `infra/terraform.tfvars`.
- **Dominio del lab:** `lab.local`, usuarios ficticios (`ana`, `bruno`, `carla`, `svc_sql`, etc.). Nunca usar datos ni contraseñas reales.

## 6. Ciclo de vida y estados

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
| Desplegado/apagado (deallocated) | Discos, IPs, red, NSGs | ~$16.80/mes por los 4 discos + IPs (cubiertas por horas gratis) |
| Sesión activa (`win`) | SIEM + DC + endpoint Windows encendidos | ~$0.22/h + discos |
| Sesión activa (`linux`) | SIEM + Ubuntu encendidos | ~$0.10/h + discos |

El **apagado automático** (`azurerm_dev_test_global_vm_shutdown_schedule`, 23:30 `SA Pacific Standard Time`) es una red de seguridad; el control real es `lab-stop.sh`, que ejecuta `az vm deallocate` (corta el cobro de cómputo; `az vm stop` NO lo hace).

Los scripts verifican que el perfil no supere `LAB_MAX_VCPUS` (6) antes de encender.

## 7. Diseño de costo (resumen; detalle en `costos.md`)

- Todas las VMs usan SKUs `B2ps_v2`/`B2pls_v2`: relación precio/RAM razonable y disponibles en West US 2.
- No se usan las VMs gratuitas de 1 GB porque Elastic, Kibana y Windows Server no funcionan decentemente con 1 GB y porque consumirían 2 de los 6 vCPU.
- El atacante corre en el host local: no se paga una VM atacante.
- El crédito se estira con sesiones de estudio (idealmente ≤10 h/semana) y `terraform destroy` cuando se pausa más de una semana.

## 8. Lo que Terraform NO crea (a propósito)

- Elastic Stack, Sysmon, reglas de auditoría, dominio `lab.local`, usuarios, DVWA/Juice Shop y reglas de detección: son parte del aprendizaje y se documentan como labs con outputs reales.
- Presupuestos/alertas: se crean una vez en el portal (ver `costos.md`).
- Backend remoto de Terraform: el state es local; suficiente para un lab de una persona.

## 9. Reproducibilidad y publicación

- `terraform init && terraform validate && terraform plan` funcionan sin crear recursos.
- Cualquiera con una suscripción Azure puede reproducir el lab cambiando `terraform.tfvars` (región, IP, prefijo, credenciales).
- El repo no contiene secretos, state, tfvars ni evidencia cruda.
- La evidencia publicada usa outputs reales de ejecuciones propias; las IPs públicas propias se pueden enmascarar y las privadas del lab (`10.20.x.x`) se mantienen para que las reglas sean legibles.
