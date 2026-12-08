#!/usr/bin/env bash
# Mostra em tempo real os pacotes registrados pelo firewall (prefixo "FW-").
# Deixe rodando em um terminal do ALVO durante a gravação.
[[ $EUID -eq 0 ]] || { echo "[!] Execute como root: sudo $0"; exit 1; }

echo "[*] Aguardando eventos do firewall... (Ctrl+C para sair)"
if command -v journalctl >/dev/null 2>&1; then
    journalctl -k -f -n 0 | grep --line-buffered "FW-"
else
    dmesg -w | grep --line-buffered "FW-"
fi
