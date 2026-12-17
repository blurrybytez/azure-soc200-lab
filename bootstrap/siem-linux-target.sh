#!/usr/bin/env bash
# Bootstrap del objetivo Linux dentro de soc200-siem:
# usuarios de laboratorio, SSH con password, Apache/PHP, MariaDB con SQLi,
# reglas de auditd y app web vulnerable controlada.
set -euo pipefail

# 1) Usuarios ficticios con contrasenas debiles (solo laboratorio aislado)
for u in ana bruno; do
  id "$u" >/dev/null 2>&1 || useradd -m -s /bin/bash "$u"
done
echo 'ana:Password123!' | chpasswd
echo 'bruno:Welcome2026!' | chpasswd

# 2) SSH con autenticacion por password para los labs de fuerza bruta
# Debe empezar con "10-" para tener prioridad sobre 50-cloud-init.conf (PasswordAuthentication no)
rm -f /etc/ssh/sshd_config.d/99-soc200-lab.conf
cat >/etc/ssh/sshd_config.d/10-soc200-lab.conf <<'SSHD'
PasswordAuthentication yes
KbdInteractiveAuthentication no
SSHD
sshd -t && systemctl reload ssh

# 3) Base de datos y app web deliberadamente vulnerable
systemctl enable --now mariadb
mysql <<'SQL'
CREATE DATABASE IF NOT EXISTS labdb;
CREATE USER IF NOT EXISTS 'webapp'@'localhost' IDENTIFIED BY 'WebAppLab2026!';
GRANT ALL PRIVILEGES ON labdb.* TO 'webapp'@'localhost';
FLUSH PRIVILEGES;
USE labdb;
CREATE TABLE IF NOT EXISTS users (
  id INT AUTO_INCREMENT PRIMARY KEY,
  username VARCHAR(64),
  password VARCHAR(64),
  role VARCHAR(32)
);
INSERT INTO users (username, password, role)
SELECT 'ana', 'Password123!', 'admin' FROM DUAL
WHERE NOT EXISTS (SELECT 1 FROM users WHERE username='ana');
INSERT INTO users (username, password, role)
SELECT 'bruno', 'Welcome2026!', 'user' FROM DUAL
WHERE NOT EXISTS (SELECT 1 FROM users WHERE username='bruno');
SQL

cat >/var/www/html/index.html <<'HTML'
<!doctype html><html><head><title>SOC-200 Lab - Internal Portal</title></head>
<body><h1>Internal Portal (lab)</h1><ul>
<li><a href="/ping.php">Network Diagnostic</a></li>
<li><a href="/login.php">Staff Login</a></li>
</ul></body></html>
HTML

cat >/var/www/html/ping.php <<'PHP'
<?php
$ip = isset($_GET['ip']) ? $_GET['ip'] : '127.0.0.1';
echo "<h2>Network diagnostic</h2><pre>";
echo htmlspecialchars(shell_exec("ping -c 1 " . $ip));
echo "</pre>";
PHP

cat >/var/www/html/login.php <<'PHP'
<?php
$user = isset($_GET['user']) ? $_GET['user'] : '';
$pass = isset($_GET['pass']) ? $_GET['pass'] : '';
echo "<h2>Staff login</h2>";
if ($user !== '') {
  $conn = new mysqli('localhost', 'webapp', 'WebAppLab2026!', 'labdb');
  if ($conn->connect_error) { die("DB error"); }
  $sql = "SELECT id, username, role FROM users WHERE username='$user' AND password='$pass'";
  $res = $conn->query($sql);
  if ($res && $res->num_rows > 0) {
    while ($row = $res->fetch_assoc()) { echo "Welcome " . htmlspecialchars($row['username']) . " (" . htmlspecialchars($row['role']) . ")<br>"; }
  } else {
    echo "Invalid credentials";
  }
}
?>
PHP
chown -R www-data:www-data /var/www/html
systemctl enable --now apache2

# 4) Reglas de auditd
cat >/etc/audit/rules.d/soc200.rules <<'AUDIT'
-w /etc/passwd -p wa -k identity
-w /etc/shadow -p rwa -k identity
-w /etc/sudoers -p wa -k privilege
-w /etc/sudoers.d/ -p wa -k privilege
-a always,exit -F arch=b64 -S execve -k exec
AUDIT
augenrules --load >/dev/null 2>&1 || true
systemctl restart auditd || true

echo "OK: usuarios, SSH password, Apache/PHP, MariaDB y auditd configurados."
systemctl is-active apache2 mariadb auditd
