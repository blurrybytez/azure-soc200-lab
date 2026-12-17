# Ejecutar en soc200-dc y soc200-win. Descarga Sysmon, Winlogbeat y Filebeat desde soc200-siem:8080.
# Requiere que soc200-siem sirva /srv/labfiles con Sysmon.zip, sysmonconfig.xml, winlogbeat.zip y filebeat.zip.
$ErrorActionPreference = 'Stop'
$dir = 'C:\labtools'; New-Item -ItemType Directory -Force -Path $dir | Out-Null
if (-not (Test-Path "$dir\Sysmon\Sysmon64.exe")) {
  Invoke-WebRequest 'http://10.20.10.10:8080/Sysmon.zip' -OutFile "$dir\Sysmon.zip" -UseBasicParsing
  Expand-Archive "$dir\Sysmon.zip" -DestinationPath "$dir\Sysmon" -Force
  Invoke-WebRequest 'http://10.20.10.10:8080/sysmonconfig.xml' -OutFile "$dir\sysmonconfig.xml" -UseBasicParsing
  & "$dir\Sysmon\Sysmon64.exe" -accepteula -i "$dir\sysmonconfig.xml" | Out-String | Write-Output
}
if (-not (Test-Path "$dir\winlogbeat\winlogbeat.exe")) {
  Invoke-WebRequest 'http://10.20.10.10:8080/winlogbeat.zip' -OutFile "$dir\winlogbeat.zip" -UseBasicParsing
  Expand-Archive "$dir\winlogbeat.zip" -DestinationPath "$dir\wb-tmp" -Force
  Move-Item (Get-ChildItem "$dir\wb-tmp" -Directory | Select-Object -First 1).FullName "$dir\winlogbeat"
}
$wb = @'
winlogbeat.event_logs:
  - name: Security
  - name: System
  - name: Application
  - name: Microsoft-Windows-Sysmon/Operational
  - name: Microsoft-Windows-PowerShell/Operational
  - name: Windows PowerShell
  - name: Microsoft-Windows-Windows Defender/Operational
  - name: Directory Service
  - name: Microsoft-Windows-Windows Firewall With Advanced Security/Firewall
    ignore_older: 72h
output.elasticsearch:
  hosts: ["http://10.20.10.10:9200"]
  index: "soc200-windows-%{+yyyy.MM.dd}"
setup.ilm.enabled: false
setup.template.name: "soc200-windows"
setup.template.pattern: "soc200-windows-*"
logging.level: warning
'@
Set-Content "$dir\winlogbeat\winlogbeat.yml" $wb -Encoding ASCII
Set-Location "$dir\winlogbeat"
if (-not (Get-Service winlogbeat -ErrorAction SilentlyContinue)) { & .\install-service-winlogbeat.ps1 | Out-Null }
Start-Service winlogbeat
if ($env:COMPUTERNAME -eq 'soc200-win') {
  if (-not (Test-Path "$dir\filebeat\filebeat.exe")) {
    Invoke-WebRequest 'http://10.20.10.10:8080/filebeat.zip' -OutFile "$dir\filebeat.zip" -UseBasicParsing
    Expand-Archive "$dir\filebeat.zip" -DestinationPath "$dir\fb-tmp" -Force
    Move-Item (Get-ChildItem "$dir\fb-tmp" -Directory | Select-Object -First 1).FullName "$dir\filebeat"
  }
  $fb = @'
filebeat.inputs:
  - type: filestream
    id: iis-logs
    enabled: true
    paths: [C:\inetpub\logs\LogFiles\W3SVC1\*.log]
    fields: { log_source: iis }
    fields_under_root: true
output.elasticsearch:
  hosts: ["http://10.20.10.10:9200"]
  index: "soc200-iis-%{+yyyy.MM.dd}"
setup.ilm.enabled: false
setup.template.name: "soc200-iis"
setup.template.pattern: "soc200-iis-*"
logging.level: warning
'@
  Set-Content "$dir\filebeat\filebeat.yml" $fb -Encoding ASCII
  Set-Location "$dir\filebeat"
  if (-not (Get-Service filebeat -ErrorAction SilentlyContinue)) { & .\install-service-filebeat.ps1 | Out-Null }
  Start-Service filebeat
}
Write-Output ("OK telemetry " + $env:COMPUTERNAME)
