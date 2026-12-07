"""SAMBA - coleta uma sessao pelo BLE e grava o CSV no formato do aplicativo.

Formato (igual a app/lib/funcionalidades/medicao/aplicacao/csv_sessao.dart):
    sequencia,timestamp_us,forca_n,status
uma linha por amostra, ponto decimal, '\\n' no fim de cada linha.

Mesmas regras do ControladorMedicao (docs/architecture.md):
  - amostra cuja sequencia ou timestamp nao avance e descartada e contada;
  - salto de sequencia e contado como perda;
  - no salto a celula e comprimida: a forca e gravada com o sinal invertido (positiva no exercicio);
    em remada e extensora o sinal do equipamento e mantido (tracao positiva).
  - depois do STOP espera a fila do firmware esvaziar (~0,6 s sem pacotes).

Uso (na pasta firmware/ferramentas):
    python coleta_sessao.py salto --tara                 # tara com a plataforma vazia, coleta ate Enter
    python coleta_sessao.py salto --segundos 20
    python coleta_sessao.py remada --saida remada_01.csv
Saida padrao: data/raw/<exercicio>_<AAAAMMDD_HHMMSS>.csv na raiz do repositorio.
"""

import argparse
import asyncio
import datetime
import pathlib
import sys
import time

from bleak import BleakClient, BleakScanner

from samba_ble_cliente import (G, OP_MODO_BRUTO, OP_START, OP_STOP, OP_TARE, UUID_ESTADO, UUID_MEDICAO,
                               UUID_SERVICO, comando, decodifica_estado, decodifica_pacote, espera_fim_do_fluxo,
                               nomes_status, pede_intervalo_curto)

ST_SATURACAO, ST_TARA, ST_SEM_CAL, ST_ERRO_ADC, ST_MODO_BRUTO = 1, 2, 4, 8, 16
RAIZ = pathlib.Path(__file__).resolve().parents[2]


class Sessao:
    def __init__(self, inverter):
        self.inverter = inverter
        self.amostras = []  # (sequencia, timestamp_us, forca_n, status)
        self.pacotes = self.perdidas = self.descartadas = self.invalidos = 0
        self.saturadas = self.erro_adc = 0
        self.bruto = False

    def recebe(self, _, dados):
        try:
            lote = decodifica_pacote(bytes(dados))
        except ValueError:
            self.invalidos += 1
            return
        self.pacotes += 1
        for seq, t_us, mN, st in lote:
            if self.amostras:
                seq0, t0 = self.amostras[-1][0], self.amostras[-1][1]
                if seq <= seq0 or t_us <= t0:
                    self.descartadas += 1
                    continue
                self.perdidas += seq - seq0 - 1
            else:
                self.perdidas += seq  # a sequencia comeca em 0 a cada START
            f = mN / 1000.0  # PacoteMedicao: mN / 1000
            if self.inverter:
                f = 0.0 - f
            if st & ST_SATURACAO:
                self.saturadas += 1
            if st & ST_ERRO_ADC:
                self.erro_adc += 1
            if st & ST_MODO_BRUTO:
                self.bruto = True
            self.amostras.append((seq, t_us, f, st))

    def csv(self):
        linhas = ["sequencia,timestamp_us,forca_n,status\n"]
        linhas += ["%d,%d,%r,%d\n" % a for a in self.amostras]
        return "".join(linhas)


async def espera_enter_ou(segundos, s):
    """Mostra o progresso a cada 1 s; termina com Enter ou depois de 'segundos'."""
    fim = time.perf_counter() + segundos if segundos else None
    tecla = asyncio.get_running_loop().run_in_executor(None, sys.stdin.readline) if not segundos else None
    ant = 0
    while True:
        await asyncio.sleep(1.0)
        n = len(s.amostras)
        f = s.amostras[-1][2] if s.amostras else 0.0
        print("  %6d leituras (+%4d/s) | forca atual %8.1f N | perdidas %d" % (n, n - ant, f, s.perdidas), flush=True)
        ant = n
        if fim and time.perf_counter() >= fim:
            return
        if tecla and tecla.done():
            return


async def principal(a):
    print("Procurando o SAMBA...")
    disp = await BleakScanner.find_device_by_filter(
        lambda d, ad: (ad.local_name or d.name) == "SAMBA" or UUID_SERVICO in [u.lower() for u in (ad.service_uuids or [])],
        timeout=15.0)
    if disp is None:
        print("SAMBA nao encontrado. A chave da placa esta ligada? Outro aparelho esta conectado nela?")
        return 1
    s = Sessao(inverter=(a.exercicio == "salto"))
    async with BleakClient(disp) as cli:
        pede_intervalo_curto(cli)
        est = decodifica_estado(bytes(await cli.read_gatt_char(UUID_ESTADO)))
        print("Conectado | MTU %d | status %s | fator %.7f mN/contagem" % (cli.mtu_size, nomes_status(est["status"]),
                                                                       est["fator"]))
        if est["status"] & ST_SEM_CAL:
            print("AVISO: placa SEM calibracao: a forca usa o fator nominal da etiqueta (estimativa).")
        if est["status"] & ST_ERRO_ADC:
            print("ERRO: bit 3 (erro no ADC) ligado. A chave da bateria esta ligada? Coleta cancelada.")
            return 1
        await cli.start_notify(UUID_MEDICAO, s.recebe)
        await comando(cli, OP_MODO_BRUTO, 0)
        if a.tara:
            print("Tara: %s, sem tocar..." % ("plataforma vazia" if a.exercicio == "salto" else "celula sem carga"))
            await comando(cli, OP_TARE)
            await asyncio.sleep(1.5)
        if a.exercicio == "salto":
            print("Suba na plataforma e fique PARADO pelo menos 1 s antes do 1o salto (estimativa da massa).")
        await comando(cli, OP_START)
        print("Coletando%s..." % (" por %g s" % a.segundos if a.segundos else " (Enter para parar)"))
        try:
            await espera_enter_ou(a.segundos, s)
        finally:
            await comando(cli, OP_STOP)
        if await espera_fim_do_fluxo(lambda: s.pacotes, limite=180.0, silencio=3.0) is None:
            print("AVISO: os pacotes nao pararam de chegar 180 s depois do STOP")

    if s.bruto:
        print("ERRO: a placa estava em modo bruto (contagens, nao newtons). CSV nao gravado.")
        return 1
    if len(s.amostras) < 2:
        print("Nenhuma leitura recebida. CSV nao gravado.")
        return 1
    saida = pathlib.Path(a.saida) if a.saida else (
        RAIZ / "data" / "raw" / ("%s_%s.csv" % (a.exercicio, datetime.datetime.now().strftime("%Y%m%d_%H%M%S"))))
    saida.parent.mkdir(parents=True, exist_ok=True)
    saida.write_text(s.csv(), encoding="utf-8", newline="")

    am = s.amostras
    dur = (am[-1][1] - am[0][1]) / 1e6
    forcas = [x[2] for x in am]
    print("\n===== Sessao =====")
    print("arquivo: %s" % saida)
    print("%d leituras em %.2f s (%.1f leituras/s) | %d pacotes" % (len(am), dur, (len(am) - 1) / dur, s.pacotes))
    completo = s.perdidas == 0 and s.descartadas == 0 and s.invalidos == 0 and am[0][0] == 0
    print("integridade: %s | perdidas %d | descartadas %d | pacotes invalidos %d" % (
        "COMPLETA" if completo else "INCOMPLETA", s.perdidas, s.descartadas, s.invalidos))
    print("forca: min %.1f N | max %.1f N" % (min(forcas), max(forcas)))
    if s.saturadas or s.erro_adc:
        print("ATENCAO: %d leituras com saturacao, %d com erro no ADC" % (s.saturadas, s.erro_adc))
    if a.exercicio == "salto":
        janela = [x[2] for x in am if x[1] - am[0][1] <= 1_000_000]
        m = sum(janela) / len(janela)
        print("1o segundo: media %.1f N (= %.1f kg). O processador exige media > 200 N e desvio < 2%% "
              "da media numa janela de 1 s parado." % (m, m / G))
        if m < 0:
            print("ATENCAO: forca negativa parado na plataforma: o sinal do equipamento esta invertido "
                  "(SINAL_TRACAO no config.h ou calibracao).")
    return 0


def argumentos():
    p = argparse.ArgumentParser(description="Coleta uma sessao do SAMBA e grava o CSV no formato do app")
    p.add_argument("exercicio", choices=["salto", "remada", "extensora"])
    p.add_argument("--segundos", type=float, default=0, help="duracao; sem a opcao, coleta ate Enter")
    p.add_argument("--tara", action="store_true", help="faz a tara antes (celula ou plataforma sem carga)")
    p.add_argument("--saida", help="arquivo CSV (padrao: data/raw/<exercicio>_<data_hora>.csv)")
    return p.parse_args()


if __name__ == "__main__":
    sys.exit(asyncio.run(principal(argumentos())))
