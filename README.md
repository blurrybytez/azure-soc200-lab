# Azure SOC-200 Lab

Laboratorio reproducible y efímero en Azure para practicar análisis defensivo y detección de ataques, alineado al temario SOC-200/OSDA. Corre en una suscripción **Azure for Students** propia, con datos ficticios, sesiones cortas y guardrails para que el gasto no supere el crédito de $100.

> **Aviso.** Este repositorio crea infraestructura deliberadamente abierta *dentro de la VNet del lab* (tráfico entre VMs permitido, SIEM de laboratorio, Windows Server de evaluación). Úsalo solo en tu suscripción, con datos ficticios y sin exponerlo a Internet. No hay afiliación con OffSec; "SOC-200" y "OSDA" se mencionan solo como referencia del temario de estudio. El material del curso es de uso personal y no se incluye en este repo.

## Qué crea

| Componente | Recursos |
|---|---|
| **Red** | Resource group `rg-soc200-lab`, VNet `vnet-soc200` (`10.20.0.0/16`), subredes `snet-siem` (`10.20.10.0/24`) y `snet-win` (`10.20.20.0/24`) |
| **Seguridad** | NSG por subred: solo el SIEM tiene IP pública (SSH/Kibana/Elastic/HTTP/WireGuard desde `admin_ip_cidr`); las VMs Windows solo aceptan tráfico desde la VNet |
| **SIEM + objetivo Linux** | `soc200-siem` — `Standard_B2as_v2` (2 vCPU / 8 GB), Ubuntu 22.04, disco SSD 64 GB, IP privada `10.20.10.10` + IP pública única. Elasticsearch, Kibana, Apache + PHP + MariaDB, SSH, auditd, Snort, Filebeat |
| **Domain Controller** | `soc200-dc` — `Standard_B2as_v2` (2 vCPU / 8 GB), Windows Server 2022 Datacenter (smalldisk-g2), disco SSD 64 GB, IP privada `10.20.20.10` (AD DS `lab.local`, DNS, Sysmon, Winlogbeat) |
| **Windows endpoint / IIS** | `soc200-win` — `Standard_B2as_v2` (2 vCPU / 8 GB), Windows Server 2022 Datacenter (smalldisk-g2), disco SSD 64 GB, IP privada `10.20.20.21` (unido a `lab.local`, Sysmon, PowerShell logging, IIS, Winlogbeat + Filebeat) |
| **Apagado automático** | Shutdown diario 23:30 (`SA Pacific Standard Time`) como red de seguridad |
| **Scripts** | `lab-apply.sh`, `lab-start.sh`, `lab-stop.sh`, `lab-status.sh`, `lab-cost.sh`, `lab-guardrails.sh`, `lab-ssh.sh`, `lab-rdp.sh`, `lab-destroy.sh` |

El atacante y las herramientas de análisis corren en el **host local Arch Linux** (costo Azure $0). El acceso validado es SSH al SIEM + túneles SSH / `ProxyJump` hacia `10.20.x.x`; el NSG también deja reservado UDP 51820 para una VPN WireGuard del lab (bootstrap opcional).

## Arquitectura

```mermaid
flowchart LR
  subgraph LOCAL["Host local (sin costo Azure)"]
    A["Atacante / analista<br/>az · terraform · SSH jump · túneles"]
  end
  subgraph AZ["Azure · North Central US · rg-soc200-lab · 10.20.0.0/16"]
    S["soc200-siem · 10.20.10.10<br/>B2as_v2 · 8 GB · IP pública única<br/>Elastic + Kibana · Apache/PHP/MariaDB<br/>Snort · auditd · Filebeat"]
    D["soc200-dc · 10.20.20.10<br/>B2as_v2 · 8 GB · solo IP privada<br/>AD DS lab.local · Winlogbeat"]
    W["soc200-win · 10.20.20.21<br/>B2as_v2 · 8 GB · solo IP privada<br/>Sysmon · PowerShell logging · IIS · Winlogbeat"]
  end
  A -- "SSH 22 / Kibana 5601 / HTTP 80<br/>solo admin_ip_cidr" --> S
  A -. "SSH -J / túneles locales" .-> D & W
  W -- "Winlogbeat (Security, Sysmon, PowerShell)" --> S
  D -- "Winlogbeat (AD DS, Kerberos, NTLM)" --> S
  W -- "SMB / Kerberos / LDAP" --> D
```

Detalle completo (direccionamiento, NSG, cobertura del temario, telemetría, ciclo de vida): [`docs/arquitectura.md`](docs/arquitectura.md).

## Cobertura del temario

El diseño cubre los temas del PDF del curso con VMs, telemetría y detecciones practicables:

| Tema | Componente principal del lab |
|---|---|
| Attacker Methodology / MITRE ATT&CK | Red segmentada + atacante local + mapeo ATT&CK por lab |
| Windows Endpoint Introduction | `soc200-win` y `soc200-dc` con Sysmon, auditoría, PowerShell logging |
| Windows Server Side Attacks | IIS + `cmd.aspx` de laboratorio en `soc200-win`; Apache/PHP con command injection y SQLi en `soc200-siem` |
| Windows Client Side Attacks | PowerShell encoded/obfuscación y logging en `soc200-win` (Office/macros: pendiente de instalar Office) |
| Windows Privilege Escalation / Persistence | Servicios, Run keys, tareas programadas, usuarios locales |
| Linux Endpoint Introduction | `soc200-siem`: auditd, journald/rsyslog, Apache logs, app vulnerable, Python/Ansible |
| Linux Server Side Attacks / Privilege Escalation | SSH con usuarios de laboratorio (Hydra), Apache + MariaDB (SQLi), auditd, SUID/permisos |
| Network Detections | Snort en `soc200-siem` con reglas locales y alertas a Elastic |
| Antivirus Alerts and Evasion | Defender + AMSI + PowerShell logging en `soc200-win` (bypass AMSI: laboratorio pendiente) |
| Network Evasion and Tunneling | Túneles SSH, `netsh portproxy` en Windows, iptables y reglas Snort (labs pendientes) |
| Active Directory Enumeration / Lateral Movement / Persistence | DC `lab.local` + endpoint unido: usuarios/SPN, ticket 4769, cambios de grupo, Pass-the-Hash/Kerberoasting (pendiente) |
| SIEM Part One / Part Two | Elasticsearch + Kibana + Filebeat/Winlogbeat, 12 reglas KQL y alertas; capstone multi-fase adaptado |
| Challenges | Labs adicionales y tuning de reglas sobre los mismos componentes |

Matriz completa tema por tema: [`docs/arquitectura.md`](docs/arquitectura.md#4-cobertura-del-temario-soc-200).

## Diseño de costo (resumen)

- **Límite de Azure for Students:** 6 vCPU regionales, $100 de crédito y 3 VMs máximo (la cuota cuenta VMs desplegadas aunque estén apagadas).
- **Límite de gasto verificado:** `spendingLimit = On` en el perfil de facturación de la suscripción (2026-12-17). El gasto no debería superar el crédito; no pasar a pay-as-you-go, no agregar método de pago ni desactivar el límite.
- **Región:** North Central US (permitida por la política de la suscripción, con SKUs B-series x64 disponibles).
- **Tarifas North Central US (USD/h):** SIEM `B2as_v2` Linux `$0.0752`; DC y Windows `B2as_v2` `$0.0844`.
- **Perfil `win`** (SIEM + DC + Windows): **$0.244/h**. **Perfil `mixed`** (SIEM + Windows): **$0.1596/h**. **Perfil `linux`/`siem`**: **$0.0752/h**.
- **Discos:** ~$14.40/mes (3 discos SSD de 64 GB); se cobran aunque las VMs estén apagadas.
- **Plan de 12 semanas a 10 h/semana:** ~$66 (cómputo ~$23 + discos ~$43), deja ~$34 de margen.
- **24/7 con las 3 VMs encendidas:** ~$192/mes → se agota el crédito en menos de 3 semanas.

Números, escenarios y guardrails: [`docs/costos.md`](docs/costos.md).

## Requisitos

- `az` CLI autenticado con la suscripción de Azure for Students (`az account show`).
- `terraform >= 1.7` (probado con 1.17.3; provider `azurerm ~> 4.0`, probado con 4.81.0).
- `ssh-keygen`, `curl`, `jq`, `bash` y `xfreerdp` (opcional, para RDP a través de túnel).
- Clave SSH propia para las VMs Linux: el ejemplo usa `~/.ssh/id_ed25519_soc200.pub`.

## Puesta en marcha

```bash
# 0) Clonar
git clone git@github.com:blurrybytez/azure-soc200-lab.git
cd azure-soc200-lab

# 1) Suscripción activa
az login --tenant <TENANT_ID>     # si el login multi-tenant falla, usar navegador: az login --tenant <TENANT_ID>
export ARM_SUBSCRIPTION_ID="$(az account show --query id -o tsv)"
./scripts/lab-guardrails.sh       # verifica spendingLimit, cuota y estado

# 2) Clave SSH
ssh-keygen -t ed25519 -f ~/.ssh/id_ed25519_soc200 -N "" -C "soc200-lab"

# 3) Configuración local (no se commitea)
cp infra/terraform.tfvars.example infra/terraform.tfvars
ip=$(curl -4 -s https://ifconfig.me)
sed -i "s|admin_ip_cidr.*|admin_ip_cidr     = \"${ip}/32\"|; s|ssh_public_key_path.*|ssh_public_key_path = \"~/.ssh/id_ed25519_soc200.pub\"|" infra/terraform.tfvars
export TF_VAR_admin_password='UnaPasswordLarga-2026!'

# 4) Desplegar (crea las 3 VMs; ~5-10 min la primera vez)
./scripts/lab-apply.sh

# 5) Ver inventario y arrancar una sesión de estudio
./scripts/lab-status.sh
./scripts/lab-start.sh win       # o: mixed | linux | siem | dc
./scripts/lab-ssh.sh siem        # SSH al SIEM (IP pública)

# 6) Al terminar: deallocate de todo (corta el cobro de cómputo)
./scripts/lab-stop.sh
./scripts/lab-cost.sh

# 7) Si vas a pausar más de una semana: destruir todo (deja de cobrar discos)
CONFIRM=YES ./scripts/lab-destroy.sh
```

> **Importante:** `az vm stop` **sigue cobrando** cómputo. Usá siempre `./scripts/lab-stop.sh`, que ejecuta `az vm deallocate`. Para llegar a `10.20.20.10`/`10.20.20.21` usá `ssh -J socadmin@IP_SIEM socadmin@10.20.20.x` o túneles locales `ssh -N -L PUERTO_LOCAL:10.20.20.21:80 socadmin@IP_SIEM`; las VMs Windows no tienen IP pública.

### Perfiles de sesión

| Perfil | Enciende | vCPU | Tarifa |
|---|---|---|---|
| `siem` / `linux` | `soc200-siem` (SIEM + objetivo Linux) | 2 | $0.0752/h |
| `dc` | `soc200-dc` | 2 | $0.0844/h |
| `mixed` | `soc200-siem`, `soc200-win` | 4 | $0.1596/h |
| `win` | `soc200-siem`, `soc200-dc`, `soc200-win` | 6 | $0.2440/h |

`lab-start.sh` valida el límite de 6 vCPU antes de encender.

## Costos y guardrails

- Límite de gasto de la suscripción `spendingLimit = On` + 3 VMs máximo (6 vCPU) + una sola IP pública.
- Apagado automático diario 23:30 (red de seguridad) + `lab-stop.sh` (control real).
- `lab-status.sh` muestra estado, IPs y tarifa; `lab-cost.sh` estima la sesión y el consumo reciente; `lab-guardrails.sh` revisa suscripción, `spendingLimit`, cuota y VMs encendidas.
- `lab-destroy.sh` elimina el resource group completo (requiere `CONFIRM=YES`).
- Crear alertas de presupuesto en el portal: **Cost Management + Billing → Budgets** (ej. $25/mes con avisos al 50/80/100 %). Avisan, no cortan el gasto.
- No subir `terraform.tfvars`, `terraform.tfstate`, claves ni evidencia cruda (están en `.gitignore`).

## Estado actual

- [x] Arquitectura revisada contra el PDF del curso y documentada con matriz de cobertura.
- [x] Terraform validado y desplegado en Azure for Students (3 VMs, `terraform validate` OK).
- [x] Scripts de ciclo de vida (`lab-apply/start/stop/status/cost/guardrails/ssh/destroy`).
- [x] Bootstrap ejecutado: Elasticsearch 8.19 + Kibana, Filebeat, Apache/PHP/MariaDB, auditd, Snort, AD DS `lab.local`, usuarios/SPN, Sysmon, PowerShell logging, Winlogbeat, IIS, reglas de detección y alertas.
- [ ] Bootstrap pendiente: WireGuard, Fleet/OSQuery, Office/macros, apps WordPress reales, Pass-the-Hash/Kerberoasting con herramientas, iptables/túneles, capstone completo.

## Estructura

```text
.
├── README.md
├── LICENSE
├── .gitignore
├── bootstrap/               # scripts usados para configurar SIEM, Linux target, DC y Windows
├── docs/
│   ├── arquitectura.md      # red, VMs, NSG, cobertura del temario, telemetría, ciclo de vida
│   └── costos.md            # precios, escenarios, guardrails
├── infra/
│   ├── versions.tf / variables.tf / main.tf / outputs.tf
│   ├── terraform.tfvars.example
│   ├── cloud-init/siem.yaml
│   └── .terraform.lock.hcl
├── scripts/
│   ├── lib.sh
│   ├── lab-apply.sh / lab-destroy.sh
│   ├── lab-start.sh / lab-stop.sh / lab-status.sh / lab-cost.sh / lab-guardrails.sh
│   └── lab-ssh.sh / lab-rdp.sh
└── evidence/                # local, gitignored
```

## Notas de seguridad

- El NSG solo permite administración desde `admin_ip_cidr`; si cambia la IP, actualizala y re-aplicá Terraform.
- El SIEM del lab está dentro de una VNet aislada; no lo expongas a Internet ni lo reutilices en producción.
- No uses contraseñas reales ni datos personales en `lab.local`.
- Verificá el costo en el portal antes y después de cada bloque de estudio.

## Licencia

MIT — ver [`LICENSE`](LICENSE).
