#!/usr/bin/env bash
# Executar na VM ATACANTE. Rode uma vez SEM firewall e outra COM firewall.
#
# Uso: sudo ./teste_atacante.sh <IP_DO_ALVO> <antes|depois>
set -uo pipefail
[[ $EUID -eq 0 ]] || { echo "[!] Execute como root (nmap -sS exige): sudo $0 $*"; exit 1; }

ALVO="${1:?Informe o IP do alvo. Ex.: sudo $0 192.168.56.10 antes}"
FASE="${2:-teste}"
PORTAS="21,22,23,80,443,3306,8080"
DIR="$(cd "$(dirname "$0")" && pwd)/evidencias"
mkdir -p "$DIR"
SAIDA="$DIR/defesa1_${FASE}_$(date +%H%M%S).txt"

titulo() { echo; echo "================ $* ================"; }

{
titulo "1) Varredura de portas com Nmap (SYN scan + versão)"
nmap -Pn -sS -sV --version-light -p "$PORTAS" --reason "$ALVO"

titulo "2) Teste manual com Netcat (timeout de 3s)"
for p in 21 22 23 80 3306 8080; do
    printf "porta %-5s -> " "$p"
    resp=$(timeout 4 nc -nv -w 3 "$ALVO" "$p" </dev/null 2>&1 | tr '\n' ' ')
    case "$resp" in
        *open*|*succeeded*|*Connected*) echo "ABERTA      | $resp" ;;
        *refused*)                      echo "REJEITADA   | $resp" ;;
        *)                              echo "SEM RESPOSTA (filtrada/DROP)" ;;
    esac
done

titulo "3) Acesso HTTP (serviço público)"
curl -s -m 5 "http://$ALVO" | grep -o '<h1>.*</h1>' || echo "HTTP inacessível"

titulo "4) Painel interno na porta 8080"
curl -s -m 5 "http://$ALVO:8080" || echo "8080 inacessível (bloqueada)"
} 2>&1 | tee "$SAIDA"

echo
echo "[+] Evidência salva em: $SAIDA"
