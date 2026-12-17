# Costos y guardrails — Azure SOC-200 Lab

## 1. Supuestos

- Precios de lista **pay-as-you-go** de **West US 2**, en USD, consultados vía Azure Retail Prices API el **2026-12-17**. No incluyen impuestos.
- Crédito disponible: **$100** de Azure for Students (perfil de facturación "Jose Arce").
- Horas por mes: 730 h (24/7) o 43.3 h (10 h/semana).
- Los discos administrados se cobran por mes aunque la VM esté deallocated.

## 2. Precio por hora de las VMs (West US 2)

| SKU | vCPU / RAM | Linux / h | Windows / h | Linux 24/7 | Windows 24/7 |
|---|---|---|---|---|---|
| `Standard_B2ps_v2` | 2 / 8 GB | $0.0672 | $0.0764 | $49.06/mes | $55.77/mes |
| `Standard_B2pls_v2` | 2 / 4 GB | $0.0336 | $0.0428 | $24.53/mes | $31.24/mes |
| `Standard_B4ps_v2` | 4 / 16 GB | $0.1340 | $0.1530 | $97.82/mes | $111.69/mes |
| `Standard_B2pts_v2` | 2 / 1 GB | $0.0084 | $0.0176 | gratis 750 h/mes | gratis 750 h/mes |
| `Standard_B2ats_v2` | 2 / 1 GB | $0.0094 | $0.0186 | gratis 750 h/mes | gratis 750 h/mes |

Las dos últimas son las incluidas en "Free services for 12 months" (vigentes hasta 03-09-2027). Con 1 GB de RAM solo alcanzan para un Linux mínimo; no se usan en este diseño. Las de 4/8/16 GB se pagan con el crédito.

## 3. Discos y otros recursos

| Recurso | Precio | En este lab |
|---|---|---|
| Standard SSD E6 LRS 64 GB | $4.80/mes | SIEM, DC y endpoint Windows (3 × $4.80) |
| Standard SSD E4 LRS 32 GB | $2.40/mes | Ubuntu target |
| Standard HDD S6 LRS 64 GB (alternativa) | $3.008/mes | Opción más barata y más lenta |
| Standard HDD S4 LRS 32 GB (alternativa) | $1.536/mes | Opción más barata y más lenta |
| IP pública Standard | gratis hasta 1.500 h/mes | 4 IPs × horas de sesión (muy por debajo) |
| Salida de datos | gratis hasta 15 GB/mes | Tráfico del lab (muy por debajo) |

**Costo fijo con el lab desplegado y apagado: ~$16.80/mes** (4 discos SSD). Si usás HDD para DC, endpoint y Ubuntu: ~$12.35/mes (E6 SIEM $4.80 + S6×2 $6.02 + S4 Ubuntu $1.54). Los discos son el gasto que sigue corriendo aunque no estudies: `terraform destroy` los elimina.

## 4. Tarifa por sesión

| Perfil | VMs encendidas | Tarifa | 1 h | 2 h | 4 h | 8 h |
|---|---|---|---|---|---|---|
| `siem` | SIEM | $0.0672/h | $0.07 | $0.13 | $0.27 | $0.54 |
| `dc` | DC | $0.0764/h | $0.08 | $0.15 | $0.31 | $0.61 |
| `ubuntu` | Ubuntu | $0.0336/h | $0.03 | $0.07 | $0.13 | $0.27 |
| `linux` | SIEM + Ubuntu | $0.1008/h | $0.10 | $0.20 | $0.40 | $0.81 |
| `win` | SIEM + DC + Windows endpoint | $0.2200/h | $0.22 | $0.44 | $0.88 | $1.76 |

## 5. Escenarios con $100

| Escenario | Cómputo | Discos | Total | Saldo restante |
|---|---|---|---|---|
| **A. 12 semanas, 10 h/semana** (6 sem `win`, 4 sem `linux`, 2 sem `siem`) | ~$20.10 | ~$50.40 | **~$70.50** | ~$29.50 |
| **B. 12 semanas, 20 h/semana** (misma distribución) | ~$40.20 | ~$50.40 | **~$90.60** | ~$9.40 (ajustado) |
| **C. 24/7 con perfil `win`** | ~$160.60/mes | ~$16.80/mes | **~$177.40/mes** | se agota en < 3 semanas |
| **D. Destruir al pausar** (ej. 2 bloques de 3 semanas) | igual al uso real | ~$8–13 | ahorra ~$35–40 | holgado |

Conclusión: el diseño entra en el crédito para un plan de ~12 semanas a 10 h/semana, siempre que se apague con `lab-stop.sh` al terminar cada sesión y se destruya cuando se pause más de una semana. Si vas a estudiar 20 h/semana, considerá discos HDD o destruir/recrear por bloque.

## 6. Guardrails implementados

1. **Perfiles de sesión** (`scripts/lab-start.sh`): solo enciende las VMs necesarias y valida el límite de 6 vCPU.
2. **`lab-stop.sh`**: ejecuta `az vm deallocate` (no `stop`), que corta el cobro de cómputo.
3. **Apagado automático** a las 23:30 (`SA Pacific Standard Time`) en cada VM, como red de seguridad si olvidás apagar.
4. **`lab-status.sh`**: inventario, estado, IPs y tarifa estimada por hora.
5. **`lab-cost.sh`**: costo estimado de la sesión actual y consumo facturado de los últimos 7 días (puede tardar hasta 24 h en reflejarse).
6. **NSG**: solo tu IP administra; el lab no queda expuesto a Internet.
7. **`lab-destroy.sh`**: elimina todo el resource group (requiere `CONFIRM=YES`).

No implementado en Terraform: alertas de presupuesto. Se crean una vez en el portal:

> **Cost Management + Billing → Budgets → Add**: monto mensual `$25` (o el que prefieras), alertas al 50 %, 80 % y 100 % a tu email. Un presupuesto **avisa, no corta** el gasto; el corte real es `lab-stop.sh` / `lab-destroy.sh`.

## 7. Cómo verificar el gasto

```bash
./scripts/lab-status.sh   # qué está encendido y a qué tarifa
./scripts/lab-cost.sh     # estimación de sesión + consumo reciente
az consumption usage list --start-date 2026-12-01 --end-date 2026-12-31 -o table
```

En el portal: **Cost Management + Billing → Cost analysis** filtrando por el resource group `rg-soc200-lab`, y **Credits** para ver el saldo de los $100.
