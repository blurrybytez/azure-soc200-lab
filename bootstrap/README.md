# Bootstrap

Scripts de laboratorio usados para configurar las VMs después de `terraform apply`.
Todos usan credenciales ficticias de laboratorio y deben ejecutarse solo en la VNet aislada del lab.

Orden sugerido:
1. `siem-elastic.sh` en `soc200-siem` (instala Elasticsearch 8.x + Kibana single-node).
2. `siem-linux-target.sh` en `soc200-siem` (usuarios lab, SSH password, Apache/PHP, MariaDB, app vulnerable, auditd).
3. `siem-filebeat.sh` en `soc200-siem` (envía auth/apache/auditd/snort a Elasticsearch).
4. Snort: `apt-get install -y snort`; copiar `snort-local.rules` a `/etc/snort/rules/local.rules`; poner `DEBIAN_SNORT_OPTIONS="-k none"` en `/etc/snort/snort.debian.conf`; `chown -R snort:adm /var/log/snort`; reiniciar `snort`.
5. `windows-base.ps1` en `soc200-dc` y `soc200-win` (auditoría + PowerShell logging).
6. `dc-setup.ps1 -Promote -DsrmPassword '...'` en `soc200-dc` (instala AD-DS y promueve `lab.local`); tras el reinicio, `dc-setup.ps1` para usuarios/SPN/grupos/auditoría DS.
7. Unir `soc200-win` a `lab.local` con `Add-Computer -DomainName lab.local -Credential (Get-Credential LAB\socadmin) -Restart`.
8. En `soc200-siem`, servir archivos en `:8080` (`/srv/labfiles`: `Sysmon.zip`, `sysmonconfig.xml`, `winlogbeat.zip`, `filebeat.zip`) y ejecutar `windows-telemetry.ps1` en ambas VMs Windows.
9. `win-iis.ps1` en `soc200-win` (IIS + ASP.NET + `cmd.aspx` de laboratorio).

Los scripts se ejecutaron con `az vm run-command invoke` o por SSH y se dejaron como referencia reproducible.
