#!/usr/bin/env bash
# DEFESA 1 - Filtragem de tráfego e controle de acesso a serviços/portas
#
# Política: "tudo que não é explicitamente permitido é negado" (default deny).
#   80/tcp  HTTP  -> liberado para qualquer origem (serviço público)
#   22/tcp  SSH   -> liberado SOMENTE para o IP do administrador
#   23/tcp  Telnet-> REJEITADO (o cliente recebe RST: "connection refused")
#   demais        -> DESCARTADOS silenciosamente (DROP: "filtered" no nmap)
#
# Uso: sudo ADMIN_IP=192.168.56.1 ./firewall.sh
set -euo pipefail
[[ $EUID -eq 0 ]] || { echo "[!] Execute como root: sudo $0"; exit 1; }

ADMIN_IP="${ADMIN_IP:-192.168.56.1}"

echo "[*] Limpando regras anteriores..."
iptables -F
iptables -X
iptables -Z

echo "[*] Definindo políticas padrão (INPUT/FORWARD = DROP)..."
iptables -P INPUT DROP
iptables -P FORWARD DROP
iptables -P OUTPUT ACCEPT

# Loopback e conexões já estabelecidas (respostas do próprio servidor)
iptables -A INPUT -i lo -j ACCEPT
iptables -A INPUT -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT
iptables -A INPUT -m conntrack --ctstate INVALID -j DROP

# Ping permitido, mas limitado (evita ICMP flood)
iptables -A INPUT -p icmp --icmp-type echo-request \
         -m limit --limit 1/s --limit-burst 5 -j ACCEPT

# Serviço público
iptables -A INPUT -p tcp --dport 80 -m conntrack --ctstate NEW -j ACCEPT

# Serviço administrativo: apenas o IP do administrador
iptables -A INPUT -p tcp -s "$ADMIN_IP" --dport 22 -m conntrack --ctstate NEW -j ACCEPT
iptables -A INPUT -p tcp --dport 22 -m limit --limit 10/min \
         -j LOG --log-prefix "FW-SSH-NEGADO: " --log-level 4

# Serviço proibido, com resposta explícita (REJECT) para comparar com DROP
iptables -A INPUT -p tcp --dport 23 \
         -j LOG --log-prefix "FW-TELNET-REJEITADO: " --log-level 4
iptables -A INPUT -p tcp --dport 23 -j REJECT --reject-with tcp-reset

# Todo o resto cai na política DROP; registramos antes (com limite p/ não lotar o log)
iptables -A INPUT -m limit --limit 10/min \
         -j LOG --log-prefix "FW-DROP: " --log-level 4

# IPv6: sem isso, um atacante poderia contornar o firewall via IPv6
ip6tables -F
ip6tables -X
ip6tables -P INPUT DROP
ip6tables -P FORWARD DROP
ip6tables -P OUTPUT ACCEPT
ip6tables -A INPUT -i lo -j ACCEPT
ip6tables -A INPUT -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT
ip6tables -A INPUT -p ipv6-icmp -j ACCEPT

echo
echo "[+] Defesa 1 ativa. SSH liberado apenas para: $ADMIN_IP"
echo
iptables -L INPUT -n -v --line-numbers
