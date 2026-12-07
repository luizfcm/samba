import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:samba_app/funcionalidades/medicao/dominio/processador_salto.dart';
import 'package:samba_app/nucleo/aquisicao/series_simuladas.dart';
import 'package:samba_app/nucleo/modelos/amostra_forca.dart';

List<AmostraForca> amostras(List<double> forcasN) => [
  for (var indice = 0; indice < forcasN.length; indice++)
    AmostraForca(
      sequencia: indice,
      timestampUs: indice * 1000,
      forcaN: forcasN[indice],
      status: 0,
    ),
];

ResultadoSalto processar(List<double> forcasN) => const ProcessadorSalto()
    .processar(amostras: amostras(forcasN), parametros: {});

ResultadoSaltoIndividual saltoComVoo(double tempoVooS) =>
    ResultadoSaltoIndividual(
      massaKg: 75,
      forcaConsistente: true,
      inicioS: 0,
      decolagemS: 0,
      aterrissagemS: tempoVooS,
      tempoVooS: tempoVooS,
      velocidadeDecolagemMs: 0,
      potenciaMaximaW: 0,
      forcaMaximaN: 0,
      velocidadeMinimaMs: null,
      tempoFrenagemS: null,
      impulsoExcentricoNs: null,
      rfdFrenagemNPorS: null,
      impulsoConcentricoNs: 0,
      forcaMaximaConcentricaN: 0,
      potenciaMediaConcentricaW: null,
      pontos: const [],
    );

List<double> serieSemContramovimento() {
  const massaKg = 75.0;
  const pesoN = massaKg * 9.81;
  // Propulsão de 0,3 s a partir do repouso até v = g × 0,4 / 2.
  const amplitudeMs2 = 9.81 * 0.4 / 2 * pi / (2 * 0.3);
  final propulsao = [
    for (var indice = 0; indice < 300; indice++)
      massaKg * (9.81 + amplitudeMs2 * sin(pi * indice / 300)),
  ];
  return [
    ...List.filled(2000, pesoN),
    ...propulsao,
    ...List.filled(400, 0.0),
    ...propulsao,
    ...List.filled(2000, pesoN),
  ];
}

void main() {
  group('ProcessadorSalto', () {
    // v = g × tempoVooS / 2 e h = g × tempoVooS² / 8, com tempoVooS = 0,4 s.
    const decolagemMs = 9.81 * 0.4 / 2;
    const alturaM = 9.81 * 0.4 * 0.4 / 8;

    void verificarSaltos(
      ResultadoSalto resultado, {
      required double toleranciaMassa,
      required double toleranciaVelocidade,
      required double toleranciaAltura,
    }) {
      expect(resultado.massaKg, closeTo(75, 75 * toleranciaMassa));
      expect(resultado.saltos, hasLength(10));
      for (final salto in resultado.saltos) {
        expect(salto.tempoVooS, closeTo(0.4, 0.002));
        expect(
          salto.velocidadeDecolagemMs,
          closeTo(decolagemMs, decolagemMs * toleranciaVelocidade),
        );
        expect(salto.alturaVooM, closeTo(alturaM, alturaM * toleranciaAltura));
        expect(
          salto.alturaVelocidadeM,
          closeTo(alturaM, alturaM * toleranciaAltura),
        );
      }
    }

    test('mede massa, voo, velocidade e altura sem ruído', () {
      final resultado = processar(gerarSerieSalto(ruidoN: 0));

      verificarSaltos(
        resultado,
        toleranciaMassa: 0.005,
        toleranciaVelocidade: 0.02,
        toleranciaAltura: 0.03,
      );
    });

    test('mede massa, voo, velocidade e altura com ruído', () {
      final resultado = processar(gerarSerieSalto());

      verificarSaltos(
        resultado,
        toleranciaMassa: 0.01,
        toleranciaVelocidade: 0.03,
        toleranciaAltura: 0.04,
      );
    });

    test('descreve o primeiro salto da decolagem à aterrissagem', () {
      final salto = processar(gerarSerieSalto(ruidoN: 0)).saltos.first;

      // Repouso de 2 s, descida e propulsão de 0,3 s cada e voo de 0,4 s. A
      // primeira amostra fora do peso é a de 2,001 s; a integração começa
      // 30 ms antes.
      expect(salto.inicioS, closeTo(1.971, 1e-9));
      expect(salto.decolagemS, 2.6);
      expect(salto.aterrissagemS, 3.0);
      expect(salto.pontos.first.tempoS, salto.inicioS);
      expect(salto.pontos.first.velocidadeMs, 0);
      expect(salto.pontos.last.velocidadeMs, salto.velocidadeDecolagemMs);
      expect(salto.potenciaMaximaW, greaterThan(0));
      expect(salto.forcaMaximaN, greaterThan(75 * 9.81));
      expect(salto.pontos.clear, throwsUnsupportedError);
    });

    test('a altura acompanha o tempo de voo e define o melhor salto', () {
      final resultado = processar([
        ...gerarSerieSalto(saltos: 1, ruidoN: 0),
        ...gerarSerieSalto(saltos: 1, tempoVooS: 0.5, ruidoN: 0),
      ]);
      // h = g × tempoVooS² / 8 com 0,4 s e 0,5 s.
      const alturaMaiorM = 9.81 * 0.5 * 0.5 / 8;

      final [primeiro, segundo] = resultado.saltos;
      expect(primeiro.alturaVooM, closeTo(alturaM, alturaM * 0.03));
      expect(segundo.tempoVooS, closeTo(0.5, 0.002));
      expect(segundo.alturaVooM, closeTo(alturaMaiorM, alturaMaiorM * 0.03));
      expect(
        segundo.alturaVelocidadeM,
        closeTo(alturaMaiorM, alturaMaiorM * 0.03),
      );
      expect(resultado.melhorSalto, same(segundo));
      expect(
        resultado.alturaMediaM,
        closeTo((primeiro.alturaVooM + segundo.alturaVooM) / 2, 1e-12),
      );
    });

    test('estima a massa no primeiro repouso depois da plataforma vazia', () {
      final resultado = processar([
        ...List.filled(3000, 0.0),
        ...gerarSerieSalto(),
      ]);

      expect(resultado.massaKg, closeTo(75, 75 * 0.005));
      expect(resultado.saltos, hasLength(10));
      // 3 s de plataforma vazia e 2 s de repouso antes da primeira descida; o
      // ruído de ±2 N adia o início do movimento em cerca de 3 ms, e a
      // integração começa 30 ms antes dele.
      expect(resultado.saltos.first.inicioS, closeTo(4.973, 0.002));
    });

    test('não começa a integração antes da aterrissagem anterior', () {
      final resultado =
          const ProcessadorSalto(antecedenciaIntegracaoUs: 10000000).processar(
            amostras: amostras(gerarSerieSalto(saltos: 2, ruidoN: 0)),
            parametros: {},
          );

      final [primeiro, segundo] = resultado.saltos;
      // Sem salto anterior, o limite é o começo da série.
      expect(primeiro.inicioS, 0);
      expect(segundo.inicioS, primeiro.aterrissagemS);
    });

    test('começa a integração no início do movimento sem antecedência', () {
      final salto = const ProcessadorSalto(antecedenciaIntegracaoUs: 0)
          .processar(
            amostras: amostras(gerarSerieSalto(ruidoN: 0)),
            parametros: {},
          )
          .saltos
          .first;

      expect(salto.inicioS, closeTo(2.001, 1e-9));
    });

    test('usa o peso do repouso antes de cada salto', () {
      // 1,5 s estável com 90% do peso, como a pessoa ainda subindo.
      final resultado = processar([
        ...List.filled(1500, 0.9 * 75 * 9.81),
        ...gerarSerieSalto(saltos: 2, ruidoN: 0),
      ]);

      expect(resultado.saltos, hasLength(2));
      for (final salto in resultado.saltos) {
        expect(salto.massaKg, closeTo(75, 1e-6));
        expect(
          salto.velocidadeDecolagemMs,
          closeTo(decolagemMs, decolagemMs * 0.005),
        );
      }
      expect(resultado.massaKg, closeTo(75, 1e-6));
    });

    test('usa o primeiro repouso como massa quando não há saltos', () {
      final resultado = processar([
        ...List.filled(1500, 0.9 * 75 * 9.81),
        ...List.filled(1500, 75 * 9.81),
      ]);

      expect(resultado.saltos, isEmpty);
      expect(resultado.massaKg, closeTo(0.9 * 75, 1e-6));
    });

    test('mede só o voo do salto anterior ao primeiro repouso', () {
      final resultado = processar(gerarSerieSalto().sublist(2000));

      expect(resultado.massaKg, closeTo(75, 75 * 0.01));
      expect(resultado.saltos, hasLength(10));
      final primeiro = resultado.saltos.first;
      expect(primeiro.tempoVooS, closeTo(0.4, 0.002));
      expect(primeiro.massaKg, isNull);
      expect(primeiro.forcaConsistente, isFalse);
      expect(resultado.saltos.skip(1).map((salto) => salto.massaKg), [
        for (var salto = 1; salto < 10; salto++) closeTo(75, 75 * 0.01),
      ]);
    });

    test(
      'conta os saltos contínuos, com força só no que tem repouso antes',
      () {
        // Repouso de 2 s só no começo; entre os saltos, só a aterrissagem, a
        // descida e a propulsão, 0,9 s, menos que a janela de 1 s do peso.
        List<double> ciclo(double tempoVooS) => gerarSerieSalto(
          saltos: 1,
          tempoVooS: tempoVooS,
          ruidoN: 0,
        ).sublist(2000, 2000 + 900 + (tempoVooS * 1000).round());
        final resultado = processar([
          ...List.filled(2000, 75 * 9.81),
          ...ciclo(0.4),
          ...ciclo(0.38),
          ...ciclo(0.35),
          ...List.filled(1000, 75 * 9.81),
        ]);

        expect(resultado.saltos.map((salto) => salto.tempoVooS), [
          closeTo(0.4, 0.002),
          closeTo(0.38, 0.002),
          closeTo(0.35, 0.002),
        ]);
        // Alturas proporcionais a 0,16, 0,1444 e 0,1225:
        // 100 × (1 − 0,4269 / (0,16 × 3)) = 11,06 %.
        expect(resultado.indiceFadigaPercentual, closeTo(11.06, 0.5));
        final [primeiro, ...seguintes] = resultado.saltos;
        expect(primeiro.massaKg, closeTo(75, 1e-6));
        expect(primeiro.forcaConsistente, isTrue);
        for (final salto in seguintes) {
          expect(salto.massaKg, isNull);
          expect(salto.forcaConsistente, isFalse);
          expect(salto.velocidadeDecolagemMs, isNull);
          expect(salto.alturaVelocidadeM, isNull);
          expect(salto.impulsoConcentricoNs, isNull);
          expect(salto.potenciaMaximaW, isNull);
          expect(salto.pontos, isEmpty);
        }
        expect(resultado.massaKg, closeTo(75, 1e-6));
      },
    );

    test('não conta a plataforma vazia no começo da série como voo', () {
      final resultado = processar([
        ...List.filled(300, 0.0),
        ...gerarSerieSalto(saltos: 1, ruidoN: 0),
      ]);

      expect(resultado.saltos, hasLength(1));
      expect(resultado.saltos.single.decolagemS, 2.9);
    });

    test('não encerra o voo numa vibração mais curta que a confirmação', () {
      const pesoN = 75 * 9.81;
      final serie = gerarSerieSalto(saltos: 1, ruidoN: 0);
      // Voo de 2,6 a 3,0 s; vibração de 15 ms acima do limite em 2,7 s.
      serie.setAll(2700, List.filled(15, pesoN));

      final salto = processar(serie).saltos.single;

      expect(salto.decolagemS, 2.6);
      expect(salto.aterrissagemS, 3.0);
    });

    test('não divide o voo numa vibração mais curta que o contato mínimo', () {
      const pesoN = 75 * 9.81;
      // Voo de 2,6 a 3,0 s; 25 ms acima do limite confirmam uma aterrissagem
      // em 2,7 s, e em 2,65 s deixariam um primeiro trecho de só 50 ms.
      for (final inicioVibracao in [2700, 2650]) {
        final serie = gerarSerieSalto(saltos: 1, ruidoN: 0)
          ..setAll(inicioVibracao, List.filled(25, pesoN));

        final salto = processar(serie).saltos.single;

        expect(salto.decolagemS, 2.6, reason: '$inicioVibracao');
        expect(salto.aterrissagemS, 3.0, reason: '$inicioVibracao');
      }
    });

    test('não une ao voo o rebote logo depois da aterrissagem', () {
      // Aterrissagem em 3,0 s; 30 ms depois, a força cai abaixo do limite por
      // 10 ms, como no impacto das coletas reais.
      final serie = gerarSerieSalto(saltos: 1, ruidoN: 0)
        ..setAll(3030, List.filled(10, 0.0));

      final salto = processar(serie).saltos.single;

      expect(salto.aterrissagemS, 3.0);
    });

    test('separa os voos com um contato a partir do mínimo', () {
      const pesoN = 75 * 9.81;
      final serie = gerarSerieSalto(saltos: 1, ruidoN: 0)
        ..setAll(2700, List.filled(100, pesoN));

      final [primeiro, segundo] = processar(serie).saltos;

      expect(primeiro.aterrissagemS, 2.7);
      expect(segundo.decolagemS, 2.8);
      expect(segundo.aterrissagemS, 3.0);
    });

    test('marca a força inconsistente quando as alturas não conferem', () {
      final forcasN = gerarSerieSalto(saltos: 1, ruidoN: 0);
      // 60 N a mais na propulsão, de 2,3 a 2,6 s: v sobe cerca de
      // 60 × 0,3 / 75 = 0,24 m/s, e a altura pela velocidade, cerca de 26%.
      for (var indice = 2300; indice < 2600; indice++) {
        forcasN[indice] += 60;
      }

      final salto = processar(forcasN).saltos.single;
      final tolerante = const ProcessadorSalto(
        diferencaMaximaAlturasPercentual: 30,
      ).processar(amostras: amostras(forcasN), parametros: {}).saltos.single;

      expect(
        processar(gerarSerieSalto(ruidoN: 0)).saltos,
        everyElement(
          isA<ResultadoSaltoIndividual>().having(
            (salto) => salto.forcaConsistente,
            'forcaConsistente',
            isTrue,
          ),
        ),
      );
      expect(salto.forcaConsistente, isFalse);
      expect(salto.alturaVooM, closeTo(alturaM, alturaM * 0.03));
      expect(tolerante.forcaConsistente, isTrue);
    });

    test('ignora a pessoa fora da plataforma como voo', () {
      final resultado = processar([
        ...gerarSerieSalto(saltos: 1, ruidoN: 0),
        ...List.filled(4000, 0.0),
        ...gerarSerieSalto(saltos: 1, ruidoN: 0),
      ]);

      // Os 4 s fora da plataforma dariam 9,81 × 4² / 8 = 19,6 m de altura.
      expect(resultado.saltos, hasLength(2));
      for (final salto in resultado.saltos) {
        expect(salto.tempoVooS, closeTo(0.4, 0.002));
      }
      expect(resultado.melhorSalto!.alturaVooM, lessThan(0.2));
    });

    test('devolve resultado vazio sem repouso com a pessoa parada', () {
      for (final forcasN in [
        List.filled(3000, 0.0),
        List.filled(3000, 150.0),
        gerarSerieSalto().sublist(0, 500),
        <double>[],
      ]) {
        final resultado = processar(forcasN);

        expect(resultado.massaKg, isNull);
        expect(resultado.saltos, isEmpty);
        expect(resultado.melhorSalto, isNull);
      }
    });

    test('não encontra saltos numa série sem voo', () {
      final resultado = processar(List.filled(3000, 75 * 9.81));

      expect(resultado.massaKg, closeTo(75, 1e-9));
      expect(resultado.saltos, isEmpty);
      expect(resultado.alturaMediaM, isNull);
      expect(resultado.melhorSalto, isNull);
    });

    test('separa a frenagem e a propulsão pela velocidade', () {
      final salto = processar(gerarSerieSalto(ruidoN: 0)).saltos.first;

      // Fim da descida: v = −2 × 4 × 0,3 / π = −0,7639 m/s.
      expect(salto.velocidadeMinimaMs, closeTo(-0.7639, 0.0001));
      // Retorno a v = 0 após 0,1065 s de propulsão, com amostras de 1 ms.
      expect(salto.tempoFrenagemS, closeTo(0.1065, 0.001));
      // m × |v mín| = 75 × 0,764 e m × v decolagem = 75 × 1,962.
      expect(salto.impulsoExcentricoNs, closeTo(57.30, 57.30 * 0.01));
      expect(salto.impulsoConcentricoNs, closeTo(147.15, 147.15 * 0.01));
      // m × (g + A2), com A2 = (1,962 + 0,764) × π / 0,6.
      expect(salto.forcaMaximaConcentricaN, closeTo(1806, 1));
      // m × (g × Δh + v²/2) / Δt na propulsão.
      expect(salto.potenciaMediaConcentricaW, closeTo(1632, 1632 * 0.01));
      // (1697 N − m × g) / 0,1065 s.
      expect(salto.rfdFrenagemNPorS, closeTo(9025, 9025 * 0.01));
      expect(salto.pontos.first.forcaN, closeTo(75 * 9.81, 75 * 9.81 * 0.05));
    });

    test('começa a propulsão no início do salto sem contramovimento', () {
      final resultado = processar(serieSemContramovimento());
      final salto = resultado.saltos.single;

      expect(salto.velocidadeMinimaMs, isNull);
      expect(salto.tempoFrenagemS, isNull);
      expect(salto.impulsoExcentricoNs, isNull);
      expect(salto.rfdFrenagemNPorS, isNull);
      // Sem frenagem, o impulso concêntrico vai de v = 0 até a decolagem.
      expect(
        salto.impulsoConcentricoNs,
        closeTo(resultado.massaKg! * salto.velocidadeDecolagemMs!, 1e-9),
      );
      expect(salto.forcaMaximaConcentricaN, salto.forcaMaximaN);
      expect(salto.potenciaMediaConcentricaW, greaterThan(0));
    });

    test('calcula o índice de fadiga pelas alturas', () {
      final resultado = ResultadoSalto(
        massaKg: 75,
        saltos: [saltoComVoo(0.4), saltoComVoo(0.3), saltoComVoo(0.2)],
      );

      // Alturas proporcionais a 0,16, 0,09 e 0,04:
      // 100 × (1 − 0,29 / (0,16 × 3)) = 39,583 %.
      expect(resultado.indiceFadigaPercentual, closeTo(39.583, 0.001));
    });

    test('não há fadiga entre saltos iguais da série simulada', () {
      final resultado = processar(gerarSerieSalto(ruidoN: 0));

      expect(resultado.indiceFadigaPercentual, closeTo(0, 1e-9));
    });

    test('não calcula o índice de fadiga com menos de dois saltos', () {
      expect(
        ResultadoSalto(
          massaKg: 75,
          saltos: [saltoComVoo(0.4)],
        ).indiceFadigaPercentual,
        isNull,
      );
      expect(
        ResultadoSalto(massaKg: 75, saltos: []).indiceFadigaPercentual,
        isNull,
      );
    });

    test('rejeita timestamps fora de ordem', () {
      final serie = amostras(gerarSerieSalto(saltos: 1));
      serie[100] = AmostraForca(
        sequencia: 100,
        timestampUs: serie[99].timestampUs - 500,
        forcaN: serie[100].forcaN,
        status: 0,
      );

      expect(
        () =>
            const ProcessadorSalto().processar(amostras: serie, parametros: {}),
        throwsArgumentError,
      );
    });
  });
}
