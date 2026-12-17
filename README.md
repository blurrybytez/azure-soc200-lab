# Azure SOC-200 Lab

Laboratorio reproducible y efímero en Azure para estudiar análisis defensivo y detección de ataques (alineado al temario SOC-200/OSDA) mientras ahorro para la certificación oficial. Todo corre en una suscripción **Azure for Students** propia, con datos ficticios y sesiones cortas que caben en el crédito de $100.

> **Aviso.** Este repositorio crea infraestructura deliberadamente abierta *dentro de la VNet del lab* (tráfico entre VMs permitido, SIEM sin TLS, Windows Server de evaluación). Úsalo solo en tu suscripción, con datos ficticios y sin exponerlo a Internet. No hay afiliación con OffSec; "SOC-200" y "OSDA" se mencionan solo como referencia del temario de estudio. El material del curso es de uso personal y no se incluye en este repo.

## Qué crea

| Componente | Recursos |
|---|---|
| **Red** | Resource group `rg-soc200-lab`, VNet `vnet-soc200` (`10.20.0.0/16`), subredes `snet-siem`, `snet-win`, `snet-linux` |
| **Seguridad** | NSG por subred: administración (SSH/RDP/WinRM/Kibana) solo desde `admin_ip_cidr`; tráfico intra-VNet permitido para simular ataques |
| **SIEM** | `soc200-siem` — `Standard_B2ps_v2` (2 vCPU / 8 GB), Ubuntu 22.04, disco SSD 64 GB, IP `10.20.10.10` |
| **Domain Controller** | `soc200-dc` — `Standard_B2ps_v2` (2 vCPU / 8 GB), Windows Server 2022 Desktop Experience, disco SSD 64 GB, IP `10.20.20.10` |
| **Endpoint Windows** | `soc200-win` — `Standard_B2ps_v2` (2 vCPU / 8 GB), Windows Server 2022 Desktop Experience, disco SSD 64 GB, IP `10.20.20.21` |
| **Objetivo Linux** | `soc200-ubuntu` — `Standard_B2pls_v2` (2 vCPU / 4 GB), Ubuntu 22.04 con `auditd` y `nginx`, disco SSD 32 GB, IP `10.20.30.10` |
| **Apagado automático** | Shutdown diario 23:30 (`SA Pacific Standard Time`) como red de seguridad |
| **Scripts** | `lab-apply.sh`, `lab-start.sh`, `lab-stop.sh`, `lab-status.sh`, `lab-cost.sh`, `lab-ssh.sh`, `lab-rdp.sh`, `lab-destroy.sh` |

El atacante y las herramientas de análisis corren en el **host local Arch Linux** (costo Azure $0). La consola de Kibana se usa desde el navegador local.

## Arquitectura

```mermaid
flowchart LR
  subgraph LOCAL["Host local Arch Linux"]
    A["Atacante / analista<br/>az · terraform · herramientas"]
  end
  subgraph AZ["Azure · West US 2 · rg-soc200-lab · 10.20.0.0/16"]
    S["soc200-siem<br/>B2ps_v2 · 8 GB · ELK"]
    D["soc200-dc<br/>B2ps_v2 · 8 GB · AD lab.local"]
    W["soc200-win<br/>B2ps_v2 · 8 GB · Sysmon"]
    U["soc200-ubuntu<br/>B2pls_v2 · 4 GB · auditd"]
  end
  A -- "SSH/RDP/Kibana<br/>solo admin_ip_cidr" --> S & D & W & U
  W -- "Winlogbeat / Agent" --> S
  D -- "Winlogbeat / Agent" --> S
  U -- "Filebeat / Auditbeat" --> S
  W -- "SMB / Kerberos / LDAP / RDP" --> D
```

Detalle completo (direccionamiento, NSG, flujo de telemetría, ciclo de vida): [`docs/arquitectura.md`](docs/arquitectura.md).

## Diseño de costo (resumen)

- **Límite de Azure for Students:** 6 vCPU regionales y $100 de crédito. Cada VM usa 2 vCPU, así que **nunca hay más de 3 encendidas**.
- **Región:** West US 2 (B-series disponibles para esta cuenta).
- **Tarifas West US 2 (USD/h):** SIEM `B2ps_v2` Linux `$0.0672`; DC y endpoint Windows `B2ps_v2` `$0.0764`; Ubuntu `B2pls_v2` `$0.0336`.
- **Perfil `win`** (SIEM + DC + endpoint): **$0.22/h**. **Perfil `linux`** (SIEM + Ubuntu): **$0.1008/h**.
- **Discos:** ~$16.80/mes con los 4 discos SSD; se cobran aunque las VMs estén apagadas.
- **Plan de 12 semanas a 10 h/semana:** ~$70 (cómputo ~$20 + discos ~$50), deja ~$30 de margen.
- **24/7 con todo encendido:** ~$177/mes → se agota el crédito en menos de 3 semanas.
- Las VMs gratuitas de 1 GB (750 h) no se usan: no alcanzan para Elastic/Kibana ni Windows Server.

Números, escenarios y guardrails: [`docs/costos.md`](docs/costos.md).

## Requisitos

- `az` CLI autenticado con la suscripción de Azure for Students (`az account show`).
- `terraform >= 1.7` (probado con 1.17.3; el lock usa `azurerm ~> 4.0`, probado con 4.81.0).
- `ssh-keygen`, `curl`, `jq`, `bash` y `xfreerdp` (opcional, para RDP).
- Clave SSH propia para las VMs Linux: el ejemplo usa `~/.ssh/id_ed25519_soc200.pub`.

## Puesta en marcha

```bash
# 0) Clonar
git clone git@github.com:blurrybytez/azure-soc200-lab.git
cd azure-soc200-lab

# 1) Suscripción activa
az login --tenant <TENANT_ID>     # si el login multi-tenant falla, usar navegador: az login --tenant <TENANT_ID>
export ARM_SUBSCRIPTION_ID="$(az account show --query id -o tsv)"

# 2) Clave SSH
ssh-keygen -t ed25519 -f ~/.ssh/id_ed25519_soc200 -N "" -C "soc200-lab"

# 3) Configuración local (no se commitea)
cp infra/terraform.tfvars.example infra/terraform.tfvars
ip=$(curl -4 -s https://ifconfig.me)
sed -i "s|admin_ip_cidr.*|admin_ip_cidr     = \"${ip}/32\"|; s|ssh_public_key_path.*|ssh_public_key_path = \"~/.ssh/id_ed25519_soc200.pub\"|" infra/terraform.tfvars
export TF_VAR_admin_password='UnaPasswordLarga-2026!'

# 4) Desplegar (crea las 4 VMs; ~5-10 min la primera vez)
./scripts/lab-apply.sh

# 5) Ver inventario y arrancar una sesión de estudio
./scripts/lab-status.sh
./scripts/lab-start.sh win       # o: linux | siem | dc | ubuntu
./scripts/lab-ssh.sh siem        # SSH al SIEM
./scripts/lab-rdp.sh dc          # RDP al DC (opcional xfreerdp)

# 6) Al terminar: deallocate de todo (corta el cobro de cómputo)
./scripts/lab-stop.sh
./scripts/lab-cost.sh

# 7) Si vas a pausar más de una semana: destruir todo (deja de cobrar discos)
CONFIRM=YES ./scripts/lab-destroy.sh
```

> **Importante:** `az vm stop` **sigue cobrando** cómputo. Usá siempre `./scripts/lab-stop.sh`, que ejecuta `az vm deallocate`.

### Perfiles de sesión

| Perfil | Enciende | vCPU | Tarifa |
|---|---|---|---|
| `siem` | `soc200-siem` | 2 | $0.0672/h |
| `dc` | `soc200-dc` | 2 | $0.0764/h |
| `ubuntu` | `soc200-ubuntu` | 2 | $0.0336/h |
| `linux` | `soc200-siem`, `soc200-ubuntu` | 4 | $0.1008/h |
| `win` | `soc200-siem`, `soc200-dc`, `soc200-win` | 6 | $0.2200/h |

`lab-start.sh` valida el límite de 6 vCPU antes de encender. Si querés ahorrar el disco de alguna VM objetivo: `deploy_windows_target = false` o `deploy_linux_target = false` en `terraform.tfvars`.

## Costos y guardrails

- Apagado automático diario 23:30 (red de seguridad) + `lab-stop.sh` (control real).
- `lab-status.sh` muestra estado, IPs y tarifa; `lab-cost.sh` estima la sesión y el consumo reciente.
- `lab-destroy.sh` elimina el resource group completo (requiere `CONFIRM=YES`).
- Crear alertas de presupuesto en el portal: **Cost Management + Billing → Budgets** (ej. $25/mes con avisos al 50/80/100 %). Avisan, no cortan el gasto.
- No subir `terraform.tfvars`, `terraform.tfstate`, claves ni evidencia cruda (están en `.gitignore`).

## Estado actual

- [x] Arquitectura y diseño de costo documentados.
- [x] Terraform validado (`terraform validate` OK) y `terraform plan` revisado contra la suscripción (sin aplicar).
- [x] Scripts de ciclo de vida (`lab-apply/start/stop/status/cost/ssh/rdp/destroy`).
- [ ] `terraform apply` (pendiente de confirmación para empezar a gastar crédito).
- [ ] Bootstrap del lab: Elastic Stack, Sysmon/auditoría, dominio `lab.local`, usuarios, app web vulnerable.
- [ ] Ejecución de labs con outputs reales y evidencia recolectada.
- [ ] Reglas Sigma/Elastic y dashboard exportables.

## Estructura

```text
.
├── README.md
├── LICENSE
├── .gitignore
├── docs/
│   ├── arquitectura.md      # red, VMs, NSG, telemetría, ciclo de vida
│   └── costos.md            # precios, escenarios, guardrails
├── infra/
│   ├── versions.tf / variables.tf / main.tf / outputs.tf
│   ├── terraform.tfvars.example
│   ├── cloud-init/siem.yaml, ubuntu.yaml
│   └── .terraform.lock.hcl
├── scripts/
│   ├── lib.sh
│   ├── lab-apply.sh / lab-destroy.sh
│   ├── lab-start.sh / lab-stop.sh / lab-status.sh / lab-cost.sh
│   └── lab-ssh.sh / lab-rdp.sh
└── evidence/                # local, gitignored
```

## Notas de seguridad

- El NSG solo permite administración desde `admin_ip_cidr`; si cambia tu IP, actualizala y re-aplicá Terraform.
- El SIEM del lab usa Elastic sin autenticación dentro de una VNet aislada. No lo expongas a Internet ni lo reutilices en producción.
- No uses contraseñas reales ni datos personales en `lab.local`.
- Verificá el costo en el portal antes y después de cada bloque de estudio.

## Licencia

MIT — ver [`LICENSE`](LICENSE).
