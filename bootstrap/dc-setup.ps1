# Ejecutar en soc200-dc. Instala AD-DS, promueve el bosque lab.local, crea usuarios/SPN y auditoria DS.
# Pasos manuales equivalentes (dos ejecuciones por el reinicio de la promocion):
#   1) Install-WindowsFeature AD-Domain-Services -IncludeManagementTools
#      Install-ADDSForest -DomainName 'lab.local' -DomainNetbiosName 'LAB' -InstallDns -Force -SafeModeAdministratorPassword (ConvertTo-SecureString $DsrmPassword -AsPlainText -Force)
#   2) Crear usuarios y SPN (abajo)
param([string]$DsrmPassword = "REEMPLAZAR", [switch]$Promote)
$ErrorActionPreference = 'Stop'
if ($Promote) {
  Install-WindowsFeature AD-Domain-Services -IncludeManagementTools | Out-Null
  $pw = ConvertTo-SecureString $DsrmPassword -AsPlainText -Force
  Install-ADDSForest -DomainName 'lab.local' -DomainNetbiosName 'LAB' -InstallDns -Force -SafeModeAdministratorPassword $pw -NoRebootOnCompletion:$false
  return
}
Import-Module ActiveDirectory
$users = @(
  @{ n='ana'; p='Password123!'; d='Ana Torres - Finance' },
  @{ n='bruno'; p='Welcome2026!'; d='Bruno Diaz - Sales' },
  @{ n='carla'; p='Summer2026!'; d='Carla Ruiz - IT Support' },
  @{ n='svc_sql'; p='K3rber0s!Lab2026'; d='Service account SQL' },
  @{ n='svc_web'; p='H7tpSvc!Lab2026'; d='Service account Web' }
)
foreach ($u in $users) {
  if (-not (Get-ADUser -Filter "SamAccountName -eq '$($u.n)'" -ErrorAction SilentlyContinue)) {
    New-ADUser -Name $u.n -SamAccountName $u.n -UserPrincipalName "$($u.n)@lab.local" -DisplayName $u.d -AccountPassword (ConvertTo-SecureString $u.p -AsPlainText -Force) -Enabled $true -PasswordNeverExpires $true -Path 'CN=Users,DC=lab,DC=local'
  }
}
setspn -A MSSQLSvc/soc200-dc.lab.local:1433 LAB\svc_sql 2>$null | Out-Null
setspn -A HTTP/intranet.lab.local LAB\svc_web 2>$null | Out-Null
if (-not (Get-ADGroup -Filter "Name -eq 'Tier1_Admins'" -ErrorAction SilentlyContinue)) {
  New-ADGroup -Name 'Tier1_Admins' -GroupScope Global -GroupCategory Security -Path 'CN=Users,DC=lab,DC=local'
}
auditpol /set /subcategory:"Directory Service Access" /success:enable /failure:enable | Out-Null
auditpol /set /subcategory:"Directory Service Changes" /success:enable /failure:enable | Out-Null
auditpol /set /subcategory:"File System" /success:enable /failure:enable | Out-Null
auditpol /set /subcategory:"Registry" /success:enable /failure:enable | Out-Null
Write-Output "OK DC users/SPNs/audit"
