"""SAMBA - calibracao com duas massas conhecidas, pelo BLE.

Mede as contagens brutas sem carga, com a massa A e com a massa B, ajusta a reta
contagens x massa e calcula o fator (mN/contagem) com tracao positiva.

Uso (na pasta firmware/ferramentas):
    python calibracao.py tracao 12.35 8.40 [--gravar]       # massas penduradas na celula
    python calibracao.py compressao 12.35 8.40 [--gravar]   # massas sobre a plataforma
    python calibracao.py --compara cal_tracao.json cal_compressao.json [--gravar-media]
Resultado salvo em data/raw/calibracao_<sentido>_<data_hora>.json.
"""

import argparse
import asyncio
import datetime
import json
import pathlib
import struct
import sys
import time

from bleak import BleakClient, BleakScanner

from curva_calibracao import ajusta
from samba_ble_cliente import (G, OP_MODO_BRUTO, OP_SET_CAL, OP_START, OP_STOP, UUID_ESTADO, UUID_MEDICAO,
                               UUID_SERVICO, comando, decodifica_estado, decodifica_pacote, espera_fim_do_fluxo,
                               pede_intervalo_curto)

RAIZ = pathlib.Path(__file__).resolve().parents[2]
ST_SATURACAO, ST_SEM_CAL, ST_ERRO_ADC, ST_MODO_BRUTO = 1, 4, 8, 16
CONTAGENS_FUNDO = 8388608 * 128  # 2^23 x ganho 128: contagens por V/V na entrada
CAPACIDADE_KG = 2000.0
JANELA_S = 3.0     # media de cada ponto
DESCARTE_S = 0.5   # descarta o inicio da janela
LIMITE_DIF_PCT = 0.5


class Leitor:
    def __init__(self):
        self.valores = []  # (instante no PC em s, contagens, status)
        self.pacotes = 0

    def recebe(self, _, dados):
        try:
            lote = decodifica_pacote(bytes(dados))
        except ValueError:
            return
        self.pacotes += 1
        agora = time.perf_counter()
        for _seq, _t, v, st in lote:
            self.valores.append((agora, v, st))
        if len(self.valores) > 200000:
            del self.valores[:100000]

    def janela(self, t0, t1):
        return [(v, st) for (t, v, st) in self.valores if t0 <= t <= t1]


def procura():
    return BleakScanner.find_device_by_filter(
        lambda d, ad: (ad.local_name or d.name) == "SAMBA" or UUID_SERVICO in [u.lower() for u in (ad.service_uuids or [])],
        timeout=15.0)


async def entrada(msg):
    return await asyncio.get_running_loop().run_in_executor(None, input, msg)


async def mede_ponto(leitor):
    t0 = time.perf_counter() + DESCARTE_S
    await asyncio.sleep(DESCARTE_S + JANELA_S)
    js = leitor.janela(t0, t0 + JANELA_S)
    if len(js) < 500:
        return None, "poucas leituras (%d): confira a conexao" % len(js)
    if any(st & (ST_SATURACAO | ST_ERRO_ADC) for _, st in js):
        return None, "saturacao ou erro no ADC"
    if not all(st & ST_MODO_BRUTO for _, st in js):
        return None, "placa fora do modo bruto"
    v = [x for x, _ in js]
    m = sum(v) / len(v)
    dp = (sum((x - m) ** 2 for x in v) / (len(v) - 1)) ** 0.5
    return (m, dp, len(v)), None


def calcula(pontos, sentido):
    x = [p["massa_kg"] for p in pontos]
    y = [p["contagens"] for p in pontos]
    k, inter, r2 = ajusta(x, y)
    if abs(k) < 1:
        print("ERRO: a leitura quase nao mudou com a massa. A carga esta na celula?")
        return None
    fator = (1.0 if sentido == "tracao" else -1.0) * G * 1000.0 / k  # tracao positiva
    return {
        "sentido": sentido,
        "data": datetime.datetime.now().isoformat(timespec="seconds"),
        "pontos": pontos,
        "contagens_por_kg": k,
        "intercepto": inter,
        "r2": r2,
        "residuos_kg": [(b - (k * a_ + inter)) / k for a_, b in zip(x, y)],
        "fator_mN_por_contagem": fator,
        "deslocamento": int(round(pontos[0]["contagens"])),
        "sensibilidade_mV_V": abs(k) * CAPACIDADE_KG / CONTAGENS_FUNDO * 1000.0,
    }


def mostra(r):
    print("\n===== Calibracao em %s =====" % r["sentido"])
    for p, e in zip(r["pontos"], r["residuos_kg"]):
        print("  %8.3f kg  %12.1f contagens  residuo %+.3f kg" % (p["massa_kg"], p["contagens"], e))
    print("reta: %.2f contagens/kg | sensibilidade %.4f mV/V (etiqueta: 2,0)" % (
        r["contagens_por_kg"], r["sensibilidade_mV_V"]))
    if len(r["pontos"]) > 2:
        print("maior residuo: %.3f kg (linearidade)" % max(abs(e) for e in r["residuos_kg"]))
    print("FATOR = %.7f mN/contagem | deslocamento = %d" % (r["fator_mN_por_contagem"], r["deslocamento"]))


async def grava(cli, fator, desloc):
    ok = await comando(cli, OP_SET_CAL, *struct.pack("<fi", fator, int(desloc)))
    await asyncio.sleep(0.5)
    est = decodifica_estado(bytes(await cli.read_gatt_char(UUID_ESTADO)))
    print("SET_CALIBRACAO %s | placa: fator %.7f, deslocamento %d, %s" % (
        "enviado" if ok else "FALHOU", est["fator"], est["desloc"],
        "sem calibracao" if est["status"] & ST_SEM_CAL else "calibrada"))


async def coleta(a):
    print("Procurando o SAMBA...")
    disp = await procura()
    if disp is None:
        print("SAMBA nao encontrado.")
        return None
    leitor = Leitor()
    pontos = []
    res = None
    async with BleakClient(disp) as cli:
        pede_intervalo_curto(cli)
        est = decodifica_estado(bytes(await cli.read_gatt_char(UUID_ESTADO)))
        if est["status"] & ST_ERRO_ADC:
            print("ERRO: bit 3 (erro no ADC). A chave da bateria esta ligada?")
            return None
        await cli.start_notify(UUID_MEDICAO, leitor.recebe)
        await comando(cli, OP_MODO_BRUTO, 1)
        await comando(cli, OP_START)
        await asyncio.sleep(1.0)
        onde = "Pendure na celula" if a.sentido == "tracao" else "Coloque no centro da plataforma"
        etapas = [(0.0, "Retire toda a carga")] + [(m, "%s a massa de %.3f kg" % (onde, m)) for m in a.massas]
        try:
            for massa, pedido in etapas:
                while True:
                    await entrada("\n%s, espere parar de balancar e tecle Enter..." % pedido)
                    r, erro = await mede_ponto(leitor)
                    if not erro:
                        break
                    print("  ERRO: %s. Repita o ponto." % erro)
                m, dp, n = r
                print("  %.3f kg -> %.1f contagens (desvio %.0f)" % (massa, m, dp))
                pontos.append({"massa_kg": massa, "contagens": m, "desvio": dp, "n": n})
        finally:
            await comando(cli, OP_STOP)
            await espera_fim_do_fluxo(lambda: leitor.pacotes, limite=60.0, silencio=3.0)
            await comando(cli, OP_MODO_BRUTO, 0)
        if len(pontos) == len(etapas):
            res = calcula(pontos, a.sentido)
            if res and a.gravar:
                mostra(res)
                await grava(cli, res["fator_mN_por_contagem"], res["deslocamento"])
    return res


def salva(r):
    arq = RAIZ / "data" / "raw" / ("calibracao_%s_%s.json" % (r["sentido"], datetime.datetime.now().strftime("%Y%m%d_%H%M%S")))
    arq.parent.mkdir(parents=True, exist_ok=True)
    arq.write_text(json.dumps(r, indent=2, ensure_ascii=False), encoding="utf-8")
    print("salvo em %s" % arq)


async def compara(a):
    rs = [json.loads(pathlib.Path(f).read_text(encoding="utf-8")) for f in a.compara]
    t = next((r for r in rs if r["sentido"] == "tracao"), None)
    c = next((r for r in rs if r["sentido"] == "compressao"), None)
    if not t or not c:
        print("passe um arquivo de tracao e um de compressao")
        return 1
    ft, fc = t["fator_mN_por_contagem"], c["fator_mN_por_contagem"]
    if (ft > 0) != (fc > 0):
        print("ERRO: os fatores tem sinais diferentes. Confira o sentido informado em cada calibracao.")
        return 1
    dif = 100 * (ft - fc) / ((ft + fc) / 2)
    media = (ft + fc) / 2
    print("tracao %.7f | compressao %.7f | diferenca %.2f %% | media %.7f mN/contagem" % (ft, fc, dif, media))
    if abs(dif) > LIMITE_DIF_PCT:
        print("ATENCAO: diferenca acima de %.1f %%: um fator unico erra ~%.2f %% em cada sentido." % (
            LIMITE_DIF_PCT, abs(dif) / 2))
    if a.gravar_media:
        disp = await procura()
        if disp is None:
            print("SAMBA nao encontrado.")
            return 1
        async with BleakClient(disp) as cli:
            await grava(cli, media, int(round((t["deslocamento"] + c["deslocamento"]) / 2)))
    return 0


async def principal(a):
    if a.compara:
        return await compara(a)
    if not a.sentido or not 1 <= len(a.massas) <= 2 or any(m <= 0 for m in a.massas):
        print("Use: python calibracao.py tracao|compressao <massa_A_kg> [<massa_B_kg>] [--gravar]")
        return 1
    r = await coleta(a)
    if not r:
        return 1
    if not a.gravar:
        mostra(r)
        print("nao gravado na placa (use --gravar ou --compara ... --gravar-media)")
    salva(r)
    return 0


def argumentos():
    p = argparse.ArgumentParser(description="Calibracao do SAMBA com duas massas (tracao positiva)")
    p.add_argument("sentido", nargs="?", choices=["tracao", "compressao"])
    p.add_argument("massas", nargs="*", type=float, help="massa A e massa B em kg (ex.: 12.35 8.40)")
    p.add_argument("--gravar", action="store_true", help="grava fator e deslocamento na placa")
    p.add_argument("--compara", nargs=2, metavar="JSON", help="compara uma calibracao de tracao e uma de compressao")
    p.add_argument("--gravar-media", action="store_true", help="com --compara: grava a media dos dois fatores")
    return p.parse_args()


if __name__ == "__main__":
    sys.exit(asyncio.run(principal(argumentos())))
