#!/usr/bin/env bash
# Remove todas as regras e volta ao estado "sem firewall" (tudo liberado).
# Use para gravar o cenário ANTES da defesa.
set -euo pipefail
[[ $EUID -eq 0 ]] || { echo "[!] Execute como root: sudo $0"; exit 1; }

for cmd in iptables ip6tables; do
    $cmd -P INPUT ACCEPT
    $cmd -P FORWARD ACCEPT
    $cmd -P OUTPUT ACCEPT
    $cmd -F
    $cmd -X
    $cmd -Z
done

echo "[+] Firewall zerado: todas as políticas em ACCEPT, nenhuma regra ativa."
iptables -L -n -v --line-numbers
