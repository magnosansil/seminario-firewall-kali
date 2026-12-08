# Seminário #02 – Firewall no Kali Linux (iptables)

**Tema:** Firewall: filtrar o tráfego de rede e controlar o acesso a serviços e portas específicos.
**Ferramenta de defesa:** `iptables` (netfilter), que já vem no Kali.
**Ferramentas de ataque usadas para provar a defesa:** `nmap`, `netcat`, `hydra`, `curl`.

| Membro | Defesa | O que mostra |
|---|---|---|
| Membro 1 | **Defesa 1: controle de portas e serviços** | Política *default deny*: HTTP público, SSH só para o IP do admin, Telnet rejeitado e o resto descartado. Também mostra a diferença entre DROP e REJECT no Nmap. |
| Membro 2 | **Defesa 2: bloqueio dinâmico de ataques** | Usa o módulo `recent` para bloquear a força bruta SSH do Hydra e colocar scanners Nmap numa lista negra. |

Cada defesa é demonstrada em **antes e depois**: primeiro o ataque funciona sem firewall, depois o mesmo ataque falha com o firewall ativo.

---

## 1. Estrutura do projeto

```
firewall/
├── lab/
│   ├── preparar_alvo.sh        # instala/sobe SSH, Apache, usuário fraco e serviços falsos
│   ├── servicos_falsos.py      # banners falsos nas portas 21, 23, 3306, 8080
│   └── wordlist.txt            # 40 senhas para o Hydra (a correta é "senha123")
├── comum/
│   ├── reset_firewall.sh       # zera o firewall (cenário "antes")
│   ├── ver_regras.sh           # painel ao vivo das regras e contadores
│   └── monitorar_logs.sh       # logs em tempo real dos bloqueios (prefixo FW-)
├── defesa1-controle-de-portas/
│   ├── firewall.sh             # regras da Defesa 1 (rodar no ALVO)
│   └── teste_atacante.sh       # nmap + nc + curl (rodar no ATACANTE)
└── defesa2-bruteforce-portscan/
    ├── firewall.sh             # regras da Defesa 2 (rodar no ALVO)
    └── teste_atacante.sh       # hydra / nmap (rodar no ATACANTE)
```

---

## 2. Montagem do ambiente controlado

### 2.1 Topologia

```
   [ Windows host / ADMIN ]  192.168.56.1
              |
   ---------- Rede Host-Only do VirtualBox (192.168.56.0/24) ----------
              |                                   |
   [ VM ALVO - Kali ]  192.168.56.10      [ VM ATACANTE - Kali ]  192.168.56.20
   iptables, SSH, Apache, serviços falsos   nmap, hydra, netcat, curl
```

> Os IPs são exemplos. Use os que aparecerem no `ip -br a` de cada VM e ajuste os comandos.
> Alternativa no laboratório: dois notebooks na mesma rede ou um cabo direto entre eles.

### 2.2 Passo a passo

1. Instale o **VirtualBox** e baixe a imagem **Kali Linux VirtualBox** pronta em <https://www.kali.org/get-kali/#kali-virtual-machines> (usuário e senha: `kali` / `kali`).
2. Importe a imagem **duas vezes** (ou use *Clonar → Clone completo*, gerando novos MACs) e dê os nomes `kali-alvo` e `kali-atacante`.
3. Em cada VM, vá em *Configurações → Rede*:
   - Adaptador 1: **NAT** (internet para o `apt`).
   - Adaptador 2: **Placa de rede exclusiva de hospedeiro (Host-Only)**, `vboxnet0` / `VirtualBox Host-Only Ethernet Adapter`.
4. Ligue as duas VMs e anote os IPs da rede `192.168.56.x` com `ip -br a`.
5. Copie esta pasta `firewall/` para as duas VMs, usando pasta compartilhada, pendrive ou `git clone`.
6. Em cada VM, dentro da pasta, corrija as quebras de linha do Windows e dê permissão de execução:
   ```bash
   sed -i 's/\r$//' */*.sh */*.py
   chmod +x */*.sh */*.py
   ```
7. **No ALVO:**
   ```bash
   sudo ./lab/preparar_alvo.sh
   ```
8. **No ATACANTE**, teste a conectividade com `ping -c 3 192.168.56.10`.

---

## 3. Defesa 1: controle de acesso a portas e serviços (Membro 1)

### Conceitos que serão falados
- Firewall **stateful** (`conntrack`: NEW, ESTABLISHED, RELATED, INVALID).
- Política **default deny** (`-P INPUT DROP`).
- Leitura de regras **de cima para baixo**: a primeira regra que casa decide.
- **DROP × REJECT**: com DROP o Nmap mostra `filtered` (sem resposta, o atacante espera o timeout); com REJECT mostra `closed` (o RST revela que o host existe).
- **Controle por origem** (`-s ADMIN_IP`): o mesmo serviço pode ser liberado para um IP e negado para outro.

### Execução

| # | Onde | Comando | O que mostrar |
|---|---|---|---|
| 1 | ALVO | `sudo ./comum/reset_firewall.sh` | Firewall vazio, tudo em ACCEPT |
| 2 | ATACANTE | `sudo ./defesa1-controle-de-portas/teste_atacante.sh 192.168.56.10 antes` | **Antes:** todas as portas abertas, com banners de FTP, Telnet e MySQL expostos |
| 3 | ALVO (terminal 2) | `sudo ./comum/monitorar_logs.sh` | Deixar aberto |
| 4 | ALVO | `sudo ADMIN_IP=192.168.56.1 ./defesa1-controle-de-portas/firewall.sh` | Explicar cada regra listada |
| 5 | ALVO (terminal 3, opcional) | `sudo ./comum/ver_regras.sh` | Contadores subindo |
| 6 | ATACANTE | `sudo ./defesa1-controle-de-portas/teste_atacante.sh 192.168.56.10 depois` | **Depois:** 80 open, 23 closed (REJECT), resto filtered (DROP) e logs aparecendo |
| 7 | Windows (PowerShell) | `ssh aluno@192.168.56.10` (senha `senha123`) | O admin consegue entrar por SSH, mas o atacante não |

**Resultado esperado no Nmap:**

| Porta | Antes | Depois | Motivo |
|---|---|---|---|
| 21 ftp | open | filtered | política DROP |
| 22 ssh | open | filtered | só o `ADMIN_IP` passa |
| 23 telnet | open | **closed** | REJECT com `tcp-reset` |
| 80 http | open | **open** | serviço público |
| 3306 mysql | open | filtered | política DROP |
| 8080 http-alt | open | filtered | política DROP |

---

## 4. Defesa 2: bloqueio de força bruta e varredura (Membro 2)

### Conceitos que serão falados
- **Módulo `recent`**: guarda IPs e horários em listas no kernel (`/proc/net/xt_recent/`).
- **Rate limiting**: mais de 3 conexões SSH novas em 60 s fazem o IP ser bloqueado. Um usuário legítimo não percebe, mas um ataque automatizado é interrompido.
- **Lista negra de scanners (porta-armadilha)**: quem tenta uma porta que não é publicada é tratado como scanner e fica bloqueado em **todas** as portas, inclusive a 80, por 5 minutos.
- **Detecção de scans furtivos**: pacotes NULL e XMAS, e pacotes NEW sem SYN.
- **Chain própria** (`-N SSH_GUARD`) para organizar as regras.

### Execução

| # | Onde | Comando | O que mostrar |
|---|---|---|---|
| 1 | ALVO | `sudo ./comum/reset_firewall.sh` | Sem firewall |
| 2 | ATACANTE | `sudo ./defesa2-bruteforce-portscan/teste_atacante.sh 192.168.56.10 hydra antes` | **Antes:** o Hydra encontra `aluno:senha123` |
| 3 | ALVO | `sudo ./defesa2-bruteforce-portscan/firewall.sh` | Explicar SSH_GUARD e PORTSCAN |
| 4 | ALVO (terminal 2) | `sudo ./comum/monitorar_logs.sh` | Aparecem logs `FW-BRUTEFORCE` |
| 5 | ATACANTE | `sudo ./defesa2-bruteforce-portscan/teste_atacante.sh 192.168.56.10 hydra depois` | **Depois:** o Hydra trava em timeouts e não acha a senha |
| 6 | ALVO | `sudo cat /proc/net/xt_recent/SSH` | IP do atacante registrado |
| 7 | ALVO | `sudo ./defesa2-bruteforce-portscan/firewall.sh` | Reaplicar (limpa as listas) |
| 8 | ATACANTE | `sudo ./defesa2-bruteforce-portscan/teste_atacante.sh 192.168.56.10 scan depois` | O Nmap vê quase tudo `filtered` e o site **para de responder** ao atacante |
| 9 | ALVO | `sudo cat /proc/net/xt_recent/PORTSCAN` | IP na lista negra |
| 10 | Windows (navegador) | `http://192.168.56.10` | Para os outros IPs o site continua funcionando |

> Para comparar, rode também `... scan antes` com o firewall zerado.
> Para liberar o atacante manualmente: `echo / | sudo tee /proc/net/xt_recent/PORTSCAN`.

---

## 5. Roteiro do vídeo (cerca de 10 a 12 min)

1. **Abertura (30 s, os dois):** nomes, tema e objetivo.
2. **Ambiente (1 min):** mostrar as duas VMs, os IPs e a topologia.
3. **Membro 1, Defesa 1 (4 a 5 min):**
   - O que é firewall, stateful, default deny.
   - "Antes": Nmap mostrando tudo exposto ("um atacante já sabe que tem FTP, Telnet e MySQL aqui").
   - Aplicar `firewall.sh` e explicar as regras na tela.
   - "Depois": Nmap e netcat, comparando open, closed e filtered (DROP × REJECT).
   - SSH funcionando a partir do IP do admin.
4. **Membro 2, Defesa 2 (4 a 5 min):**
   - Limitação de uma regra estática: o SSH precisa ficar aberto, então o Hydra consegue atacar.
   - "Antes": o Hydra quebra a senha.
   - Aplicar `firewall.sh`, mostrar logs e `/proc/net/xt_recent/SSH`, e o Hydra falhando.
   - Nmap entrando na lista negra e perdendo até o acesso HTTP.
5. **Encerramento (30 s):** limitações (veja abaixo) e boas práticas.

**Dicas de gravação:** OBS Studio no Windows, gravando a tela inteira com as VMs lado a lado. Aumente a fonte do terminal (`Ctrl` + `+`) e use `clear` antes de cada comando. Grave cada membro em um arquivo separado e depois junte.

---

## 6. Perguntas prováveis do professor (50% da nota)

<details><summary><b>Qual a diferença entre DROP e REJECT? Qual é mais seguro?</b></summary>
DROP descarta o pacote em silêncio: o atacante não recebe resposta, espera o timeout e o Nmap marca a porta como <i>filtered</i>. REJECT devolve um erro (TCP RST ou ICMP unreachable): é mais rápido para clientes legítimos, mas confirma que o host existe. Na borda com a internet costuma-se preferir DROP; em redes internas, REJECT facilita o diagnóstico.
</details>

<details><summary><b>O que é um firewall stateful?</b></summary>
É um firewall que acompanha o estado das conexões (tabela conntrack). Com <code>ESTABLISHED,RELATED -j ACCEPT</code> não é preciso abrir portas para as respostas: só pacotes que pertencem a conexões iniciadas legitimamente voltam. Um firewall stateless avalia cada pacote isoladamente.
</details>

<details><summary><b>Por que a ordem das regras importa?</b></summary>
O iptables percorre a chain de cima para baixo, e a primeira regra com alvo terminal (ACCEPT, DROP, REJECT) decide. LOG não é terminal. Se o <code>ACCEPT</code> geral viesse antes do bloqueio, o bloqueio nunca seria aplicado.
</details>

<details><summary><b>O que são as chains INPUT, OUTPUT e FORWARD? E as tabelas?</b></summary>
INPUT trata pacotes destinados à própria máquina, OUTPUT os gerados por ela e FORWARD os que apenas atravessam (quando ela é roteador ou gateway). As tabelas são <code>filter</code> (padrão, filtragem), <code>nat</code> (tradução de endereços), <code>mangle</code> (alteração de cabeçalhos) e <code>raw</code> (exceções ao conntrack).
</details>

<details><summary><b>iptables, nftables e ufw: qual a diferença?</b></summary>
Os três usam o netfilter do kernel. O nftables é o sucessor moderno, e no Kali atual o comando <code>iptables</code> já é o <code>iptables-nft</code>, que traduz as regras para nftables (dá para ver com <code>sudo nft list ruleset</code>). O ufw é uma interface simplificada (<code>ufw allow 80/tcp</code>, <code>ufw limit ssh</code>) que gera regras iptables por baixo.
</details>

<details><summary><b>As regras sobrevivem a um reboot? Como persistir?</b></summary>
Não, elas ficam só na memória do kernel. Para persistir: <code>sudo apt install iptables-persistent</code> e <code>sudo iptables-save | sudo tee /etc/iptables/rules.v4</code>.
</details>

<details><summary><b>Por que configurar o ip6tables também?</b></summary>
As regras do iptables valem só para IPv4. Se o IPv6 ficar liberado, um atacante na mesma rede pode acessar os serviços pelo endereço IPv6 e contornar todo o firewall.
</details>

<details><summary><b>Como o módulo recent bloqueia o Hydra?</b></summary>
Cada SYN novo para a porta 22 grava o IP de origem e o horário na lista SSH (<code>--set</code>). A regra seguinte verifica (<code>--rcheck --seconds 60 --hitcount 4</code>) se aquele IP já fez 4 ou mais conexões em 60 s; se fez, o pacote é descartado. Como as tentativas descartadas continuam sendo registradas, o bloqueio dura enquanto o ataque continuar.
</details>

<details><summary><b>Quais as limitações dessas defesas?</b></summary>
<ul>
<li>Um ataque distribuído (vários IPs) ou muito lento passa pelo limite por IP.</li>
<li>O IP de origem pode ser falsificado, e um scan com IP forjado poderia colocar um IP legítimo na lista negra (negação de serviço).</li>
<li>O firewall de rede (camadas 3 e 4) não inspeciona o conteúdo: SQL injection ou XSS na porta 80 passam livremente. Para isso existem WAF e IDS/IPS (Snort, Suricata).</li>
<li>Ele não protege contra senha fraca: a correção definitiva é usar chave SSH e desativar a senha. O fail2ban é uma alternativa baseada em logs.</li>
</ul>
</details>

<details><summary><b>Qual a diferença entre firewall e IDS/IPS?</b></summary>
O firewall decide com base em regras de cabeçalho (IP, porta, protocolo, estado). O IDS detecta ataques analisando o conteúdo e os padrões e apenas alerta; o IPS também bloqueia. Eles se complementam.
</details>

<details><summary><b>O que o Nmap mostra como open, closed e filtered?</b></summary>
<i>open</i>: chegou SYN/ACK, há um serviço escutando. <i>closed</i>: chegou RST, o host respondeu mas não há serviço ou houve REJECT. <i>filtered</i>: não chegou resposta (ou chegou ICMP de bloqueio), indicando um firewall com DROP.
</details>

---

## 7. Checklist e cronograma

**Domingo 06/12, à noite**
- [ ] Baixar o Kali VM e criar as duas VMs com rede Host-Only
- [ ] Copiar a pasta e rodar `preparar_alvo.sh`

**Segunda 07/12**
- [ ] Ensaiar a Defesa 1 e a Defesa 2 completas (antes e depois)
- [ ] Gravar os vídeos (um trecho por membro) e guardar a pasta `evidencias/`
- [ ] Estudar a seção 6

**Terça 08/12, até 19h** *(confirme a data da sua dupla: 08 ou 15/12)*
- [ ] Enviar o vídeo no Google Classroom
- [ ] Levar notebook(s) com as VMs prontas para a apresentação ao vivo

---

## 8. Problemas comuns

| Sintoma | Solução |
|---|---|
| `bash: ./x.sh: /usr/bin/env: 'bash\r'` | Rode `sed -i 's/\r$//' */*.sh` |
| As VMs não se pingam | Confira se as duas estão no **mesmo** adaptador Host-Only e use `ip -br a` |
| O Hydra encontra a senha mesmo com a Defesa 2 | Confira se o firewall está ativo (`sudo iptables -L SSH_GUARD -n -v`) e reduza com `SSH_MAX_CONEXOES=3` |
| O atacante ficou bloqueado em tudo | Está na lista PORTSCAN: reaplique o `firewall.sh` ou aguarde 5 min |
| `Address already in use` em servicos_falsos | Já está rodando: `sudo pkill -f servicos_falsos.py` e rode o preparo de novo |
| Os logs não aparecem | Use `sudo dmesg -w \| grep FW-` |
