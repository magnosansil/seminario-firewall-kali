#!/usr/bin/env bash
# Prepara a VM ALVO (Kali) com os serviços usados nas demonstrações:
#   22/tcp SSH (real) | 80/tcp HTTP Apache (real)
#   21, 23, 3306, 8080/tcp serviços falsos (apenas banners)
set -euo pipefail
[[ $EUID -eq 0 ]] || { echo "[!] Execute como root: sudo $0"; exit 1; }

DIR="$(cd "$(dirname "$0")" && pwd)"
USUARIO="aluno"
SENHA="senha123"

echo "[*] Instalando pacotes necessários..."
apt-get update -qq
apt-get install -y -qq openssh-server apache2 iptables python3 >/dev/null

echo "[*] Configurando SSH com login por senha (necessário para a demo do Hydra)..."
cat > /etc/ssh/sshd_config.d/99-lab-firewall.conf <<'EOF'
PasswordAuthentication yes
PermitRootLogin no
MaxAuthTries 6
EOF
systemctl enable --now ssh >/dev/null 2>&1
systemctl restart ssh

echo "[*] Criando usuário de teste '$USUARIO' com senha fraca..."
id "$USUARIO" >/dev/null 2>&1 || useradd -m -s /bin/bash "$USUARIO"
echo "$USUARIO:$SENHA" | chpasswd

echo "[*] Publicando página web de teste..."
cat > /var/www/html/index.html <<'EOF'
<!doctype html>
<html lang="pt-br"><meta charset="utf-8"><title>Servidor ALVO</title>
<body style="font-family:sans-serif;text-align:center;margin-top:10%">
<h1>Servidor ALVO - Seminário Firewall</h1>
<p>Se você está vendo esta página, a porta 80/tcp está liberada.</p>
</body></html>
EOF
systemctl enable --now apache2 >/dev/null 2>&1

echo "[*] Subindo serviços falsos (21, 23, 3306, 8080)..."
pkill -f servicos_falsos.py 2>/dev/null || true
nohup python3 "$DIR/servicos_falsos.py" >/var/log/servicos_falsos.log 2>&1 &
sleep 1

echo
echo "[+] Alvo pronto. Portas escutando:"
ss -tlnp | awk 'NR==1 || /:(21|22|23|80|3306|8080) /'
echo
echo "[+] Endereços IP desta máquina:"
ip -4 -br addr show | grep -v '^lo'
