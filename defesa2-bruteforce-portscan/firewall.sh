#!/usr/bin/env bash
# DEFESA 2 - Bloqueio dinâmico de força bruta (Hydra) e varredura de portas (Nmap)
#
# Usa o módulo "recent" do iptables, que guarda IPs de origem em listas
# (/proc/net/xt_recent/<NOME>) e permite decidir com base em frequência.
#   SSH_GUARD : mais de N conexões novas ao SSH em X segundos -> bloqueio
#   PORTSCAN  : tocou em porta não publicada -> IP vai para a lista negra
#               e fica totalmente bloqueado por BLOQUEIO_SCAN segundos
#
# Uso: sudo ./firewall.sh
set -euo pipefail
[[ $EUID -eq 0 ]] || { echo "[!] Execute como root: sudo $0"; exit 1; }

SSH_MAX_CONEXOES="${SSH_MAX_CONEXOES:-4}"
SSH_JANELA="${SSH_JANELA:-60}"
BLOQUEIO_SCAN="${BLOQUEIO_SCAN:-300}"

echo "[*] Limpando regras anteriores..."
iptables -F
iptables -X
iptables -Z

iptables -P INPUT DROP
iptables -P FORWARD DROP
iptables -P OUTPUT ACCEPT

iptables -A INPUT -i lo -j ACCEPT

# 1) Quem está na lista negra de scanners não fala com mais nada
iptables -A INPUT -m recent --name PORTSCAN --rcheck --seconds "$BLOQUEIO_SCAN" -j DROP

iptables -A INPUT -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT
iptables -A INPUT -m conntrack --ctstate INVALID -j DROP

# 2) Pacotes com flags anômalas (nmap -sN / -sX / -sF) e conexões sem SYN
iptables -A INPUT -p tcp --tcp-flags ALL NONE \
         -j LOG --log-prefix "FW-NULL-SCAN: " --log-level 4
iptables -A INPUT -p tcp --tcp-flags ALL NONE -j DROP
iptables -A INPUT -p tcp --tcp-flags ALL FIN,PSH,URG \
         -j LOG --log-prefix "FW-XMAS-SCAN: " --log-level 4
iptables -A INPUT -p tcp --tcp-flags ALL FIN,PSH,URG -j DROP
iptables -A INPUT -p tcp ! --syn -m conntrack --ctstate NEW -j DROP

iptables -A INPUT -p icmp --icmp-type echo-request \
         -m limit --limit 1/s --limit-burst 5 -j ACCEPT

# 3) Serviço público
iptables -A INPUT -p tcp --dport 80 -m conntrack --ctstate NEW -j ACCEPT

# 4) SSH com proteção contra força bruta
iptables -N SSH_GUARD
iptables -A INPUT -p tcp --dport 22 -m conntrack --ctstate NEW -j SSH_GUARD
iptables -A SSH_GUARD -m recent --name SSH --set
iptables -A SSH_GUARD -m recent --name SSH --rcheck \
         --seconds "$SSH_JANELA" --hitcount "$SSH_MAX_CONEXOES" \
         -m limit --limit 6/min -j LOG --log-prefix "FW-BRUTEFORCE: " --log-level 4
iptables -A SSH_GUARD -m recent --name SSH --rcheck \
         --seconds "$SSH_JANELA" --hitcount "$SSH_MAX_CONEXOES" -j DROP
iptables -A SSH_GUARD -j ACCEPT

# 5) Qualquer outra porta TCP = sondagem -> lista negra + log
iptables -A INPUT -p tcp -m conntrack --ctstate NEW \
         -m recent --name PORTSCAN --set \
         -m limit --limit 10/min -j LOG --log-prefix "FW-PORTSCAN: " --log-level 4

# Resto: política DROP
iptables -A INPUT -m limit --limit 10/min -j LOG --log-prefix "FW-DROP: " --log-level 4

ip6tables -F
ip6tables -X
ip6tables -P INPUT DROP
ip6tables -P FORWARD DROP
ip6tables -P OUTPUT ACCEPT
ip6tables -A INPUT -i lo -j ACCEPT
ip6tables -A INPUT -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT
ip6tables -A INPUT -p ipv6-icmp -j ACCEPT

for lista in SSH PORTSCAN; do
    if [[ -w /proc/net/xt_recent/$lista ]]; then
        echo / > "/proc/net/xt_recent/$lista"
    fi
done

echo
echo "[+] Defesa 2 ativa."
echo "    SSH: máx. $((SSH_MAX_CONEXOES - 1)) conexões novas a cada ${SSH_JANELA}s por IP"
echo "    Scanner: bloqueio total por ${BLOQUEIO_SCAN}s ao tocar porta não publicada"
echo "    Listas: /proc/net/xt_recent/SSH e /proc/net/xt_recent/PORTSCAN"
echo
iptables -L INPUT -n -v --line-numbers
echo
iptables -L SSH_GUARD -n -v --line-numbers
