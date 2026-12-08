#!/usr/bin/env bash
# Painel ao vivo das regras com contadores de pacotes/bytes.
# Os contadores sobem conforme o atacante bate em cada regra: ótimo para o vídeo.
[[ $EUID -eq 0 ]] || { echo "[!] Execute como root: sudo $0"; exit 1; }

watch -n 1 -d '
iptables -L INPUT -n -v --line-numbers
echo
iptables -L SSH_GUARD -n -v --line-numbers 2>/dev/null
echo
for l in /proc/net/xt_recent/*; do
    [ -e "$l" ] || continue
    echo "== Lista $(basename "$l") =="
    cat "$l"
done
'
