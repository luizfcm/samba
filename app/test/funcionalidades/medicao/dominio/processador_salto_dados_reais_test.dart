import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:samba_app/funcionalidades/medicao/dominio/processador_salto.dart';
import 'package:samba_app/nucleo/modelos/amostra_forca.dart';

List<AmostraForca> lerColeta(String nome) => [
  for (final linha in File('test/dados_reais/$nome').readAsLinesSync().skip(1))
    if (linha.isNotEmpty) criarAmostra(linha.split(',')),
];

AmostraForca criarAmostra(List<String> colunas) => AmostraForca(
  sequencia: int.parse(colunas[0]),
  timestampUs: int.parse(colunas[1]),
  forcaN: double.parse(colunas[2]),
  status: int.parse(colunas[3]),
);

ResultadoSalto processarColeta(String nome) => const ProcessadorSalto()
    .processar(amostras: lerColeta(nome), parametros: const {});

void main() {
  group('ProcessadorSalto', () {
    test('mede os três voos da coleta de 01/12', () {
      final resultado = processarColeta('samba_salto_2026-12-01_17-07-17.csv');

      expect(resultado.saltos.map((salto) => salto.tempoVooS), [
        closeTo(0.441, 0.002),
        closeTo(0.483, 0.002),
        closeTo(0.461, 0.002),
      ]);
    });

    test('marca a força inconsistente na coleta de 01/12', () {
      final resultado = processarColeta('samba_salto_2026-12-01_17-07-17.csv');

      expect(
        resultado.saltos.map((salto) => salto.forcaConsistente),
        everyElement(isFalse),
      );
    });

    test('mede o voo da coleta de 30/11', () {
      final resultado = processarColeta('samba_salto_2026-11-30_11-08-38.csv');

      expect(resultado.saltos.single.tempoVooS, closeTo(0.450, 0.002));
    });
  });
}
