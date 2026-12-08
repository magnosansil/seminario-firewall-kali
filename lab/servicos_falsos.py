#!/usr/bin/env python3
"""Serviços falsos que apenas respondem um banner, para simular um servidor
com várias portas abertas (FTP, Telnet, MySQL, HTTP alternativo)."""
import socket
import threading

SERVICOS = {
    21: b"220 (vsFTPd 3.0.3) Servidor FTP do laboratorio\r\n",
    23: b"Ubuntu 22.04 LTS\r\nlogin: ",
    3306: b"J\x00\x00\x00\n8.0.36-lab\x00",
    8080: (b"HTTP/1.1 200 OK\r\nContent-Type: text/plain\r\n\r\n"
           b"Painel administrativo interno (porta 8080)\r\n"),
}


def servir(porta, banner):
    s = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    s.bind(("0.0.0.0", porta))
    s.listen(50)
    print(f"[+] Escutando em 0.0.0.0:{porta}", flush=True)
    while True:
        conn, addr = s.accept()
        print(f"[>] Conexão em {porta} vinda de {addr[0]}", flush=True)
        try:
            conn.sendall(banner)
        except OSError:
            pass
        finally:
            conn.close()


if __name__ == "__main__":
    for porta, banner in SERVICOS.items():
        threading.Thread(target=servir, args=(porta, banner), daemon=True).start()
    threading.Event().wait()
