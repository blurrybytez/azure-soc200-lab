# Costos y guardrails — Azure SOC-200 Lab

## 1. Supuestos

- Precios de lista **pay-as-you-go** de **West US 2**, en USD, consultados vía Azure Retail Prices API el **2026-12-17**. No incluyen impuestos.
- Crédito disponible: **$100** de Azure for Students.
- Horas por mes: 730 h (24/7) o 43.3 h (10 h/semana).
- Los discos administrados se cobran por mes aunque la VM esté deallocated.
- **Límite de gasto:** el perfil de facturación de la suscripción tiene `spendingLimit = On` (verificado el 2026-12-17), por lo que el gasto no debería superar el crédito. No cambiar la suscripción a pay-as-you-go, no agregar método de pago ni desactivar el límite. Verificar con `./scripts/lab-guardrails.sh`.
- **Una sola IP pública** (SIEM): evita el cargo por IPv4 adicional al superar las 1.500 h gratis; el resto de las VMs se administra por la VPN WireGuard del lab.

## 2. Precio por hora de las VMs (West US 2)

| SKU | vCPU / RAM | Linux / h | Windows / h | Linux 24/7 | Windows 24/7 |
|---|---|---|---|---|---|
| `Standard_B2ps_v2` | 2 / 8 GB | $0.0672 | $0.0764 | $49.06/mes | $55.77/mes |
| `Standard_B2pls_v2` | 2 / 4 GB | $0.0336 | $0.0428 | $24.53/mes | $31.24/mes |
| `Standard_B4ps_v2` | 4 / 16 GB | $0.1340 | $0.1530 | $97.82/mes | $111.69/mes |
| `Standard_B2pts_v2` | 2 / 1 GB | $0.0084 | $0.0176 | gratis 750 h/mes | gratis 750 h/mes |
| `Standard_B2ats_v2` | 2 / 1 GB | $0.0094 | $0.0186 | gratis 750 h/mes | gratis 750 h/mes |

Las dos últimas son las incluidas en "Free services for 12 months" (vigentes hasta el 03-09-2027). Con 1 GB de RAM solo alcanzan para un Linux mínimo; no se usan en este diseño. Las de 4/8/16 GB se pagan con el crédito.

## 3. Discos y otros recursos

| Recurso | Precio | En este lab |
|---|---|---|
| Standard SSD E6 LRS 64 GB | $4.80/mes | SIEM, DC y endpoint Windows (3 × $4.80) |
| Standard SSD E4 LRS 32 GB | $2.40/mes | Ubuntu target |
| Standard HDD S6 LRS 64 GB (alternativa) | $3.008/mes | Opción más barata y más lenta |
| Standard HDD S4 LRS 32 GB (alternativa) | $1.536/mes | Opción más barata y más lenta |
| IP pública Standard | gratis hasta 1.500 h/mes | 1 sola IP (SIEM) × 730 h/mes = 730 h, dentro de las 1.500 h gratis; el resto de las VMs va por VPN |
| Salida de datos | gratis hasta 15 GB/mes | Tráfico del lab (muy por debajo) |

**Costo fijo con el lab desplegado y apagado: ~$16.80/mes** (4 discos SSD). Con HDD para DC, endpoint y Ubuntu: ~$12.35/mes (E6 SIEM $4.80 + S6×2 $6.02 + S4 Ubuntu $1.54). Los discos son el gasto que sigue corriendo aunque no estudies: `terraform destroy` los elimina.

## 4. Tarifa por sesión

| Perfil | VMs encendidas | Tarifa | 1 h | 2 h | 4 h | 8 h |
|---|---|---|---|---|---|---|
| `siem` | SIEM | $0.0672/h | $0.07 | $0.13 | $0.27 | $0.54 |
| `dc` | DC | $0.0764/h | $0.08 | $0.15 | $0.31 | $0.61 |
| `ubuntu` | Ubuntu | $0.0336/h | $0.03 | $0.07 | $0.13 | $0.27 |
| `linux` | SIEM + Ubuntu | $0.1008/h | $0.10 | $0.20 | $0.40 | $0.81 |
| `mixed` | SIEM + Windows + Ubuntu | $0.1772/h | $0.18 | $0.35 | $0.71 | $1.42 |
| `win` | SIEM + DC + Windows | $0.2200/h | $0.22 | $0.44 | $0.88 | $1.76 |

## 5. Escenarios con $100

| Escenario | Cómputo | Discos | Total | Saldo restante |
|---|---|---|---|---|
| **A. 12 semanas, 10 h/semana** (1 sem `siem`, 7 sem `win`, 2 sem `mixed`, 2 sem `linux`) | ~$21.63 | ~$50.40 | **~$72.03** | ~$27.97 |
| **B. 12 semanas, 20 h/semana** (misma distribución) | ~$43.26 | ~$50.40 | **~$93.66** | ~$6.34 (ajustado) |
| **C. 24/7 con perfil `win`** | ~$160.60/mes | ~$16.80/mes | **~$177.40/mes** | se agota en < 3 semanas |
| **D. Destruir al pausar** (ej. 2 bloques de 3 semanas) | igual al uso real | ~$8–13 | ahorra ~$35–40 | holgado |

Conclusión: el diseño entra en el crédito para un plan de ~12 semanas a 10 h/semana, siempre que se apague con `lab-stop.sh` al terminar cada sesión y se destruya cuando se pause más de una semana. Si se estudia 20 h/semana, conviene usar discos HDD o destruir/recrear por bloque.

## 6. Guardrails implementados

1. **Límite de gasto de la suscripción:** `spendingLimit = On` (verificado con `./scripts/lab-guardrails.sh`). Es la barrera principal contra deuda.
2. **Perfiles de sesión** (`scripts/lab-start.sh`): solo enciende las VMs necesarias y valida el límite de 6 vCPU.
3. **`lab-stop.sh`**: ejecuta `az vm deallocate` (no `stop`), que corta el cobro de cómputo.
4. **Apagado automático** a las 23:30 (`SA Pacific Standard Time`) en cada VM, como red de seguridad si se olvida apagar.
5. **`lab-status.sh`**: inventario, estado, IPs y tarifa estimada por hora.
6. **`lab-cost.sh`**: costo estimado de la sesión actual y consumo facturado de los últimos 7 días (puede tardar hasta 24 h en reflejarse).
7. **`lab-guardrails.sh`**: suscripción, `spendingLimit`, cuota regional de vCPU y VMs encendidas.
8. **NSG y VPN**: solo la IP del analista llega al SIEM (SSH/Kibana/WireGuard); las demás VMs no tienen IP pública y se acceden por la VPN del lab.
9. **`lab-destroy.sh`**: elimina todo el resource group (requiere `CONFIRM=YES`).

Alertas de presupuesto (no cortan el gasto, pero ayudan a detectar desvíos):

> **Cost Management + Billing → Budgets → Add**: monto mensual `$25` (o el que se prefiera), alertas al 50 %, 80 % y 100 % al email. El corte real es el spending limit y `lab-stop.sh` / `lab-destroy.sh`.

## 7. Cómo verificar el gasto y el límite

```bash
./scripts/lab-guardrails.sh   # spending limit, cuota y VMs encendidas
./scripts/lab-status.sh       # qué está encendido y a qué tarifa
./scripts/lab-cost.sh         # estimación de sesión + consumo reciente
az consumption usage list --start-date 2026-12-01 --end-date 2026-12-31 -o table
```

En el portal: **Cost Management + Billing → Cost analysis** filtrando por el resource group `rg-soc200-lab`, y **Credits** para ver el saldo de los $100.
