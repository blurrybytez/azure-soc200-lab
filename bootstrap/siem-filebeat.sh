#!/usr/bin/env bash
# Configura Filebeat en soc200-siem para enviar logs locales a Elasticsearch.
set -euo pipefail
cat >/etc/filebeat/filebeat.yml <<'YAML'
filebeat.inputs:
  - type: filestream
    id: linux-auth
    enabled: true
    paths: [/var/log/auth.log]
    fields: { log_source: linux-auth }
    fields_under_root: true
  - type: filestream
    id: apache-access
    enabled: true
    paths: [/var/log/apache2/access.log]
    fields: { log_source: apache-access }
    fields_under_root: true
  - type: filestream
    id: apache-error
    enabled: true
    paths: [/var/log/apache2/error.log]
    fields: { log_source: apache-error }
    fields_under_root: true
  - type: filestream
    id: auditd
    enabled: true
    paths: [/var/log/audit/audit.log]
    fields: { log_source: auditd }
    fields_under_root: true
  - type: filestream
    id: snort
    enabled: true
    paths: [/var/log/snort/snort.alert.fast]
    fields: { log_source: snort }
    fields_under_root: true
output.elasticsearch:
  hosts: ["http://10.20.10.10:9200"]
  index: "soc200-linux-%{+yyyy.MM.dd}"
setup.ilm.enabled: false
setup.template.name: "soc200-linux"
setup.template.pattern: "soc200-linux-*"
YAML
systemctl enable --now filebeat
systemctl restart filebeat
