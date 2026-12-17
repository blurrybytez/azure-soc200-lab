# Costos y guardrails — Azure SOC-200 Lab

## 1. Supuestos

- Precios de lista **pay-as-you-go** de **North Central US**, en USD, consultados vía Azure Retail Prices API el **2026-12-17**. No incluyen impuestos.
- Crédito disponible: **$100** de Azure for Students.
- Horas por mes: 730 h (24/7) o 43.3 h (10 h/semana).
- Los discos administrados se cobran por mes aunque la VM esté deallocated.
- **Límite de gasto:** el perfil de facturación de la suscripción tiene `spendingLimit = On` (verificado el 2026-12-17), por lo que el gasto no debería superar el crédito. No cambiar la suscripción a pay-as-you-go, no agregar método de pago ni desactivar el límite. Verificar con `./scripts/lab-guardrails.sh`.
- **Una sola IP pública** (SIEM): 730 h/mes, dentro de las 1.500 h gratis; las VMs Windows se administran por túneles SSH / VPN.

## 2. Precio por hora de las VMs (North Central US)

| SKU | vCPU / RAM | Arquitectura | Linux / h | Windows / h | Linux 24/7 | Windows 24/7 |
|---|---|---|---|---|---|---|
| `Standard_B2as_v2` | 2 / 8 GB | x64 | $0.0752 | $0.0844 | $54.90/mes | $61.61/mes |
| `Standard_B2als_v2` | 2 / 4 GB | x64 | $0.0376 | $0.0468 | $27.45/mes | $34.16/mes |
| `Standard_B4as_v2` | 4 / 16 GB | x64 | $0.1504 | $0.1688 | $109.79/mes | $123.22/mes |
| `Standard_B2pts_v2` | 2 / 1 GB | Arm64 | $0.0084 | $0.0176 | gratis 750 h/mes | gratis 750 h/mes |
| `Standard_B2ats_v2` | 2 / 1 GB | Arm64 | $0.0094 | $0.0186 | gratis 750 h/mes | gratis 750 h/mes |
| `Standard_B2ps_v2` / `B2pls_v2` | 2 / 8-4 GB | **Arm64** | — | — | no usable con imágenes x64 | — |

Notas de la prueba real:
- La política `sys.regionrestriction` bloquea West US 2; North Central US fue la región elegida con SKUs disponibles y precios equivalentes a la referencia original.
- Los SKUs `B*ps_v2`/`B*pls_v2` solo aceptan arquitectura **Arm64**; las imágenes Ubuntu/Windows x64 fallan. Se usan `B2as_v2` (x64).
- La imagen `2022-datacenter-g2` exige disco de 127 GB; `2022-datacenter-smalldisk-g2` entra en 64 GB.
- Las VMs gratuitas de 1 GB son Arm64 y no alcanzan para Elastic/Kibana ni Windows Server; no se usan.

## 3. Discos y otros recursos

| Recurso | Precio | En este lab |
|---|---|---|
| Standard SSD E6 LRS 64 GB | $4.80/mes | 3 discos (SIEM, DC, WIN) = **$14.40/mes** |
| Standard HDD S6 LRS 64 GB (alternativa) | $3.008/mes | Opción más barata y más lenta |
| IP pública Standard | gratis hasta 1.500 h/mes | 1 IP × 730 h/mes = 730 h, dentro de las 1.500 h gratis |
| Salida de datos | gratis hasta 15 GB/mes | Tráfico del lab (muy por debajo) |

**Costo fijo con el lab desplegado y apagado: ~$14.40/mes** (3 discos SSD). Los discos son el gasto que sigue corriendo aunque no estudies: `terraform destroy` los elimina.

## 4. Tarifa por sesión

| Perfil | VMs encendidas | Tarifa | 1 h | 2 h | 4 h | 8 h |
|---|---|---|---|---|---|---|
| `siem` / `linux` | SIEM (SIEM + objetivo Linux) | $0.0752/h | $0.08 | $0.15 | $0.30 | $0.60 |
| `dc` | DC | $0.0844/h | $0.08 | $0.17 | $0.34 | $0.68 |
| `mixed` | SIEM + Windows | $0.1596/h | $0.16 | $0.32 | $0.64 | $1.28 |
| `win` | SIEM + DC + Windows | $0.2440/h | $0.24 | $0.49 | $0.98 | $1.95 |

## 5. Escenarios con $100

| Escenario | Cómputo | Discos | Total | Saldo restante |
|---|---|---|---|---|
| **A. 12 semanas, 10 h/semana** (1 sem `siem`, 7 sem `win`, 2 sem `mixed`, 2 sem `linux`) | ~$22.62 | ~$43.20 | **~$65.82** | ~$34.18 |
| **B. 12 semanas, 20 h/semana** (misma distribución) | ~$45.24 | ~$43.20 | **~$88.44** | ~$11.56 |
| **C. 24/7 con perfil `win`** | ~$178.12/mes | ~$14.40/mes | **~$192.52/mes** | se agota en < 3 semanas |
| **D. Destruir al pausar** (ej. 2 bloques de 3 semanas) | igual al uso real | ~$7–10 | ahorra ~$35 | holgado |

Conclusión: el diseño entra en el crédito para un plan de ~12 semanas a 10 h/semana, siempre que se apague con `lab-stop.sh` al terminar cada sesión y se destruya cuando se pause más de una semana. Si se estudia 20 h/semana, conviene destruir/recrear por bloque.

## 6. Guardrails implementados

1. **Límite de gasto de la suscripción:** `spendingLimit = On` (verificado con `./scripts/lab-guardrails.sh`). Es la barrera principal contra deuda.
2. **Perfiles de sesión** (`scripts/lab-start.sh`): solo enciende las VMs necesarias y valida el límite de 6 vCPU (3 VMs máximo desplegadas por cuota).
3. **`lab-stop.sh`**: ejecuta `az vm deallocate` (no `stop`), que corta el cobro de cómputo.
4. **Apagado automático** a las 23:30 (`SA Pacific Standard Time`) en cada VM, como red de seguridad si se olvida apagar.
5. **`lab-status.sh`**: inventario, estado, IPs y tarifa estimada por hora.
6. **`lab-cost.sh`**: costo estimado de la sesión actual y consumo facturado de los últimos 7 días (puede tardar hasta 24 h en reflejarse).
7. **`lab-guardrails.sh`**: suscripción, `spendingLimit`, cuota regional de vCPU y VMs encendidas.
8. **NSG y acceso:** solo la IP del analista llega al SIEM; las VMs Windows no tienen IP pública.
9. **`lab-destroy.sh`**: elimina todo el resource group (requiere `CONFIRM=YES`).

Alertas de presupuesto (no cortan el gasto, pero ayudan a detectar desvíos):

> **Cost Management + Billing → Budgets → Add**: monto mensual `$25` (o el que se prefiera), alertas al 50 %, 80 % y 100 % al email. El corte real es el spending limit y `lab-stop.sh` / `lab-destroy.sh`.

## 7. Cómo verificar el gasto y el límite

```bash
./scripts/lab-guardrails.sh   # spending limit, cuota y VMs encendidas
./scripts/lab-status.sh       # qué está encendido y a qué tarifa
./scripts/lab-cost.sh         # estimación de sesión + consumo reciente
az consumption usage list --start-date 2026-12-17 --end-date 2026-12-17 -o table
```

En el portal: **Cost Management + Billing → Cost analysis** filtrando por el resource group `rg-soc200-lab`, y **Credits** para ver el saldo de los $100.
