#!/usr/bin/env bash
# Instala y configura Elasticsearch 8.x + Kibana single-node en soc200-siem.
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
curl -fsSL https://artifacts.elastic.co/GPG-KEY-elasticsearch | gpg --dearmor -o /usr/share/keyrings/elasticsearch-keyring.gpg
echo "deb [signed-by=/usr/share/keyrings/elasticsearch-keyring.gpg] https://artifacts.elastic.co/packages/8.x/apt stable main" > /etc/apt/sources.list.d/elastic-8.x.list
apt-get update -qq
apt-get install -y -qq elasticsearch kibana >/tmp/elastic-install.log 2>&1
cat >/etc/elasticsearch/elasticsearch.yml <<'YAML'
cluster.name: soc200-lab
node.name: soc200-siem
path.data: /var/lib/elasticsearch
path.logs: /var/log/elasticsearch
network.host: 0.0.0.0
discovery.type: single-node
xpack.security.enabled: false
xpack.security.enrollment.enabled: false
xpack.ml.enabled: false
ingest.geoip.downloader.enabled: false
YAML
# El paquete autoconfigura passwords SSL en el keystore; con security=false hay que quitarlos
for k in xpack.security.http.ssl.keystore.secure_password xpack.security.transport.ssl.keystore.secure_password xpack.security.transport.ssl.truststore.secure_password; do
  /usr/share/elasticsearch/bin/elasticsearch-keystore remove "$k" 2>/dev/null || true
done
mkdir -p /etc/elasticsearch/jvm.options.d
printf '%s\n' '-Xms2g' '-Xmx2g' > /etc/elasticsearch/jvm.options.d/heap.options
chown root:elasticsearch /etc/elasticsearch/jvm.options.d/heap.options
K1=$(openssl rand -hex 24); K2=$(openssl rand -hex 24); K3=$(openssl rand -hex 24)
cat >/etc/kibana/kibana.yml <<YAML
server.host: "0.0.0.0"
server.port: 5601
elasticsearch.hosts: ["http://10.20.10.10:9200"]
telemetry.enabled: false
telemetry.optIn: false
xpack.encryptedSavedObjects.encryptionKey: "$K1"
xpack.security.encryptionKey: "$K2"
xpack.reporting.encryptionKey: "$K3"
YAML
systemctl daemon-reload
systemctl enable --now elasticsearch
for i in $(seq 1 60); do curl -fsS http://127.0.0.1:9200/_cluster/health >/dev/null 2>&1 && break; sleep 3; done
systemctl enable --now kibana
echo "Elasticsearch: $(curl -fsS http://127.0.0.1:9200 | grep -o '\"number\" : \"[^\"]*\"' | head -1)"
