import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:samba_app/funcionalidades/medicao/aplicacao/resumo_sessao.dart';
import 'package:samba_app/funcionalidades/medicao/dominio/exercicio.dart';
import 'package:samba_app/funcionalidades/medicao/dominio/processador_salto.dart';
import 'package:samba_app/funcionalidades/medicao/dominio/sessao_medicao.dart';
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

    // Saltos contínuos: só alguns têm 1 s parado antes, mas todos contam.
    for (final (nome, saltos, melhorVooS) in [
      ('samba_salto_2026-12-07_12-38-35.csv', 5, 0.5694),
      ('samba_salto_2026-12-07_12-40-33.csv', 8, 0.5660),
      ('samba_salto_2026-12-07_12-41-30.csv', 8, 0.5625),
    ]) {
      test('conta todos os voos da coleta $nome', () {
        final resultado = processarColeta(nome);

        expect(resultado.saltos, hasLength(saltos));
        expect(resultado.melhorSalto!.tempoVooS, closeTo(melhorVooS, 0.002));
        expect(resultado.indiceFadigaPercentual, isNotNull);
      });
    }
  });

  group('resumirSessao', () {
    test('traz as métricas do voo do melhor salto da coleta de 01/12', () {
      final sessao = SessaoMedicao(exercicio: Exercicio.salto);
      lerColeta('samba_salto_2026-12-01_17-07-17.csv')
          .forEach(sessao.adicionarAmostra);

      final resumo =
          resumirSessao(sessao, massaCorporalKg: 80.15) as ResumoSalto;

      // Melhor salto: o segundo, com voo de 0,4826 s e altura de 28,56 cm.
      expect(resumo.tempoVooS, closeTo(0.4826, 0.0005));
      // v = 9,81 × 0,4826 / 2.
      expect(resumo.velocidadeDecolagemMs, closeTo(2.367, 0.003));
      // 60,7 × 28,56 + 45,3 × 80,15 − 2055.
      expect(resumo.potenciaEstimadaW, closeTo(3309, 5));
    });
  });
}
