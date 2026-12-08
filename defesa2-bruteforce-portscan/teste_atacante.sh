#!/usr/bin/env bash
# Executar na VM ATACANTE.
#
# Uso: sudo ./teste_atacante.sh <IP_DO_ALVO> <hydra|scan> <antes|depois>
#
# IMPORTANTE: com a Defesa 2 ativa, o "scan" coloca o seu IP na lista negra
# por 5 min. Rode "hydra" primeiro ou reaplique o firewall no alvo entre os
# testes (isso limpa as listas).
set -uo pipefail
[[ $EUID -eq 0 ]] || { echo "[!] Execute como root: sudo $0 $*"; exit 1; }

ALVO="${1:?Uso: sudo $0 <IP_DO_ALVO> <hydra|scan> <antes|depois>}"
TESTE="${2:?Informe o teste: hydra ou scan}"
FASE="${3:-teste}"
BASE="$(cd "$(dirname "$0")" && pwd)"
WORDLIST="$BASE/../lab/wordlist.txt"
mkdir -p "$BASE/evidencias"
SAIDA="$BASE/evidencias/defesa2_${TESTE}_${FASE}_$(date +%H%M%S).txt"

titulo() { echo; echo "================ $* ================"; }

{
case "$TESTE" in
hydra)
    titulo "Ataque de força bruta SSH com Hydra ($(wc -l < "$WORDLIST") senhas)"
    inicio=$(date +%s)
    timeout 120 hydra -l aluno -P "$WORDLIST" -t 4 -f -I -V "ssh://$ALVO"
    echo "[i] Código de saída do hydra: $? (124 = interrompido pelo timeout de 120s)"
    echo "[i] Duração: $(( $(date +%s) - inicio ))s"

    titulo "Tentativa de SSH legítima logo após o ataque"
    timeout 8 nc -nv -w 5 "$ALVO" 22 </dev/null 2>&1 || echo "SSH sem resposta: IP bloqueado"
    ;;
scan)
    titulo "Varredura completa com Nmap (1000 portas mais comuns)"
    nmap -Pn -sS -T4 --reason "$ALVO"

    titulo "Varredura furtiva XMAS"
    nmap -Pn -sX -T4 -p 21,22,23,80,3306,8080 "$ALVO"

    titulo "Acesso ao site depois da varredura"
    curl -s -m 5 "http://$ALVO" | grep -o '<h1>.*</h1>' \
        || echo "HTTP inacessível: o IP do atacante está na lista negra"
    ;;
*)
    echo "Teste inválido: use hydra ou scan"; exit 1 ;;
esac
} 2>&1 | tee "$SAIDA"

echo
echo "[+] Evidência salva em: $SAIDA"
