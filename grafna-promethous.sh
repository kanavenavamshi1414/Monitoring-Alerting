#!/bin/bash
set -e

echo "=============================="
echo " Installing Monitoring Stack "
echo "=============================="

WORKDIR=/opt/monitoring
sudo mkdir -p $WORKDIR
cd $WORKDIR

# ============ 1. Update System ============

sudo dnf update -y
sudo dnf install -y wget curl tar

# ============ 2. Prometheus ============

sudo useradd --no-create-home --shell /sbin/nologin prometheus || true

sudo mkdir -p /etc/prometheus
sudo mkdir -p /var/lib/prometheus

sudo chown prometheus:prometheus /etc/prometheus
sudo chown prometheus:prometheus /var/lib/prometheus

curl -LO https://github.com/prometheus/prometheus/releases/download/v2.55.1/prometheus-2.55.1.linux-amd64.tar.gz

tar -xzf prometheus-2.55.1.linux-amd64.tar.gz

cd prometheus-2.55.1.linux-amd64

sudo cp prometheus promtool /usr/local/bin/

sudo chown prometheus:prometheus /usr/local/bin/prometheus
sudo chown prometheus:prometheus /usr/local/bin/promtool

sudo cp -r consoles /etc/prometheus
sudo cp -r console_libraries /etc/prometheus

sudo chown -R prometheus:prometheus /etc/prometheus

sudo tee /etc/systemd/system/prometheus.service >/dev/null <<'EOF'
[Unit]
Description=Prometheus
Wants=network-online.target
After=network-online.target

[Service]
User=prometheus
ExecStart=/usr/local/bin/prometheus 
--config.file=/etc/prometheus/prometheus.yml 
--storage.tsdb.path=/var/lib/prometheus 
--web.enable-lifecycle

Restart=always

[Install]
WantedBy=multi-user.target
EOF

# ============ 3. Grafana ============

sudo tee /etc/yum.repos.d/grafana.repo >/dev/null <<'EOF'
[grafana]
name=grafana
baseurl=https://rpm.grafana.com
repo_gpgcheck=1
enabled=1
gpgcheck=1
gpgkey=https://rpm.grafana.com/gpg.key
sslverify=1
sslcacert=/etc/pki/tls/certs/ca-bundle.crt
EOF

sudo dnf install -y grafana

sudo systemctl enable --now grafana-server

# ============ 4. Alertmanager ============

cd $WORKDIR

curl -LO https://github.com/prometheus/alertmanager/releases/download/v0.27.0/alertmanager-0.27.0.linux-amd64.tar.gz

tar -xzf alertmanager-0.27.0.linux-amd64.tar.gz

cd alertmanager-0.27.0.linux-amd64

sudo cp alertmanager amtool /usr/local/bin/

sudo mkdir -p /etc/alertmanager
sudo mkdir -p /var/lib/alertmanager

sudo chown -R prometheus:prometheus /etc/alertmanager
sudo chown -R prometheus:prometheus /var/lib/alertmanager

sudo tee /etc/alertmanager/alertmanager.yml >/dev/null <<'EOF'
route:
receiver: pagerduty

receivers:

* name: pagerduty
  pagerduty_configs:

  * routing_key: "YOUR_ROUTING_KEY"
    EOF

sudo tee /etc/systemd/system/alertmanager.service >/dev/null <<'EOF'
[Unit]
Description=Alertmanager
After=network.target

[Service]
User=prometheus
ExecStart=/usr/local/bin/alertmanager 
--config.file=/etc/alertmanager/alertmanager.yml 
--storage.path=/var/lib/alertmanager

Restart=always

[Install]
WantedBy=multi-user.target
EOF

# ============ 5. Node Exporter ============

cd $WORKDIR

sudo useradd --no-create-home --shell /sbin/nologin node_exporter || true

curl -LO https://github.com/prometheus/node_exporter/releases/download/v1.8.2/node_exporter-1.8.2.linux-amd64.tar.gz

tar -xzf node_exporter-1.8.2.linux-amd64.tar.gz

cd node_exporter-1.8.2.linux-amd64

sudo cp node_exporter /usr/local/bin/

sudo chown node_exporter:node_exporter /usr/local/bin/node_exporter

sudo tee /etc/systemd/system/node_exporter.service >/dev/null <<'EOF'
[Unit]
Description=Node Exporter
Wants=network-online.target
After=network-online.target

[Service]
User=node_exporter
ExecStart=/usr/local/bin/node_exporter

Restart=always

[Install]
WantedBy=multi-user.target
EOF

# ============ 6. Alert Rules ============

sudo tee /etc/prometheus/alert.rules.yml >/dev/null <<'EOF'
groups:

* name: system-alerts
  rules:

  * alert: InstanceDown
    expr: up == 0
    for: 1m
    labels:
    severity: critical
    EOF

# ============ 7. Prometheus Config ============

sudo tee /etc/prometheus/prometheus.yml >/dev/null <<'EOF'
global:
scrape_interval: 15s

alerting:
alertmanagers:

* static_configs:

  * targets:

    * localhost:9093

rule_files:

* alert.rules.yml

scrape_configs:

* job_name: prometheus
  static_configs:

  * targets:

    * localhost:9090

* job_name: node_exporter
  static_configs:

  * targets:

    * localhost:9100
      EOF

sudo chown prometheus:prometheus /etc/prometheus/prometheus.yml
sudo chown prometheus:prometheus /etc/prometheus/alert.rules.yml

# ============ 8. Start Services ============

sudo systemctl daemon-reload

sudo systemctl enable prometheus
sudo systemctl enable grafana-server
sudo systemctl enable alertmanager
sudo systemctl enable node_exporter

sudo systemctl restart prometheus
sudo systemctl restart grafana-server
sudo systemctl restart alertmanager
sudo systemctl restart node_exporter

echo "=============================="
echo " Installation Completed ✅"
echo "=============================="
echo "Prometheus   : http://<server-ip>:9090"
echo "Grafana      : http://<server-ip>:3000"
echo "Alertmanager : http://<server-ip>:9093"
echo "Node Exporter: http://<server-ip>:9100/metrics"

