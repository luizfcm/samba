import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:samba_app/funcionalidades/medicao/aplicacao/resumo_sessao.dart';
import 'package:samba_app/funcionalidades/medicao/dominio/exercicio.dart';
import 'package:samba_app/funcionalidades/medicao/dominio/sessao_medicao.dart';
import 'package:samba_app/interface/core/widgets/cartoes_resumo.dart';
import 'package:samba_app/interface/core/widgets/samba_metrica.dart';
import 'package:samba_app/interface/views/resultado_view.dart';
import 'package:samba_app/nucleo/aquisicao/series_simuladas.dart';
import 'package:samba_app/nucleo/modelos/amostra_forca.dart';
import 'package:samba_app/nucleo/persistencia/banco_local.dart';

SessaoMedicao criarSessao(Exercicio exercicio, List<double> forcasN) {
  final sessao = SessaoMedicao(
    exercicio: exercicio,
    inicio: DateTime.utc(2026, 11, 8, 10),
  );
  for (var indice = 0; indice < forcasN.length; indice++) {
    sessao.adicionarAmostra(
      AmostraForca(
        sequencia: indice,
        timestampUs: indice * 1000,
        forcaN: forcasN[indice],
        status: 0,
      ),
    );
  }
  sessao.finalizar(termino: DateTime.utc(2026, 11, 8, 10, 2));
  return sessao;
}

Future<void> abrirResultado(
  WidgetTester tester,
  SessaoMedicao sessao, {
  String? usuarioAtual = 'atleta-a',
  bool somenteLeitura = false,
  double? massaCorporalKg,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      routes: {
        '/resultado': (contexto) => ResultadoView(
          banco: BancoLocal(usuarioAtual: () => usuarioAtual),
          massaCorporalKg: massaCorporalKg,
        ),
      },
      home: Builder(
        builder: (contexto) => TextButton(
          onPressed: () => Navigator.pushNamed(
            contexto,
            '/resultado',
            arguments: {
              'sessao': sessao,
              'usuarioDaSessao': 'atleta-a',
              'somenteLeitura': somenteLeitura,
            },
          ),
          child: const Text('abrir'),
        ),
      ),
    ),
  );
  await tester.tap(find.text('abrir'));
  await tester.pumpAndSettle();
}

void main() {
  group('ResultadoView', () {
    for (final conta in ['atleta-b', null]) {
      testWidgets('oculta gráfico e ações com conta $conta', (tester) async {
        await abrirResultado(
          tester,
          criarSessao(Exercicio.remada, [1, 2, 3]),
          usuarioAtual: conta,
        );
        expect(find.byType(LineChart), findsNothing);
        expect(find.text('Salvar Treino'), findsNothing);
        expect(find.text('Exportar CSV'), findsNothing);
      });
    }
    testWidgets('mostra a curva da sessão e o maior pico da isometria', (
      tester,
    ) async {
      await abrirResultado(
        tester,
        criarSessao(Exercicio.remada, gerarSerieIsometria(ruidoN: 0)),
      );

      final grafico = tester.widget<LineChart>(find.byType(LineChart));
      final pontos = grafico.data.lineBarsData.single.spots;
      expect(pontos.length, lessThanOrEqualTo(1500));
      expect(
        pontos.map((ponto) => ponto.y).reduce((a, b) => a > b ? a : b),
        400,
      );
      expect(find.text('Força de Pico'), findsOneWidget);
      expect(
        find.descendant(
          of: find.ancestor(
            of: find.text('Força de Pico'),
            matching: find.byType(SambaMetrica),
          ),
          matching: find.text('400 N'),
        ),
        findsOneWidget,
      );
      expect(find.text('RFD máxima'), findsOneWidget);
      expect(find.text('RFD máxima relativa'), findsOneWidget);
      expect(find.text('Força sustentada'), findsOneWidget);
      expect(find.text('Variabilidade'), findsOneWidget);
      expect(find.text('5200 kgf/s'), findsNothing);
    });

    testWidgets('mostra a melhor altura do salto em cm', (tester) async {
      await abrirResultado(
        tester,
        criarSessao(Exercicio.salto, gerarSerieSalto(ruidoN: 0)),
      );

      // h = 9,81 × 0,4² / 8 = 0,1962 m.
      // Com saltos iguais a média também vale 19,6 cm, então cada valor é
      // procurado dentro do próprio cartão.
      expect(
        find.descendant(
          of: find.ancestor(
            of: find.text('Altura do salto'),
            matching: find.byType(SambaMetrica),
          ),
          matching: find.text('19,6 cm'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.ancestor(
            of: find.text('Altura média'),
            matching: find.byType(SambaMetrica),
          ),
          matching: find.textContaining(' cm'),
        ),
        findsOneWidget,
      );
      expect(find.text('Índice de fadiga'), findsOneWidget);
      expect(find.byType(SambaMetrica), findsAtLeastNWidgets(4));
    });

    testWidgets('repassa a massa da conta ao resumo do salto', (tester) async {
      await abrirResultado(
        tester,
        criarSessao(Exercicio.salto, gerarSerieSalto(ruidoN: 0)),
        massaCorporalKg: 75,
      );

      final cartoes = tester.widget<CartoesResumo>(find.byType(CartoesResumo));
      // h = 19,62 cm: 60,7 × 19,62 + 45,3 × 75 − 2055.
      expect(
        (cartoes.resumo as ResumoSalto).potenciaEstimadaW,
        closeTo(2533.434, 1e-6),
      );
    });

    testWidgets('sem massa da conta deixa a potência estimada nula', (
      tester,
    ) async {
      await abrirResultado(
        tester,
        criarSessao(Exercicio.salto, gerarSerieSalto(ruidoN: 0)),
      );

      final cartoes = tester.widget<CartoesResumo>(find.byType(CartoesResumo));
      expect((cartoes.resumo as ResumoSalto).potenciaEstimadaW, isNull);
    });

    testWidgets('mostra as métricas do voo quando a força bate com ele', (
      tester,
    ) async {
      await abrirResultado(
        tester,
        criarSessao(Exercicio.salto, gerarSerieSalto(saltos: 2, ruidoN: 0)),
      );

      for (final titulo in metricasDoVoo) {
        expect(find.text(titulo), findsOneWidget, reason: titulo);
      }
      // As métricas que dependem da força ficam fora por enquanto, mesmo
      // quando ela bate com o voo.
      for (final titulo in metricasDaForca) {
        expect(find.text(titulo), findsNothing, reason: titulo);
      }
    });

    for (final somenteLeitura in [false, true]) {
      testWidgets('mostra a nota fixa do tempo de voo no salto '
          '(somenteLeitura=$somenteLeitura)', (tester) async {
        await abrirResultado(
          tester,
          criarSessao(Exercicio.salto, gerarSerieSalto(ruidoN: 0)),
          somenteLeitura: somenteLeitura,
        );
        expect(find.text('Medidas pelo tempo de voo.'), findsOneWidget);
      });
    }

    testWidgets('não mostra a nota do tempo de voo na isometria', (
      tester,
    ) async {
      await abrirResultado(
        tester,
        criarSessao(Exercicio.remada, gerarSerieIsometria(ruidoN: 0)),
      );
      expect(find.text('Medidas pelo tempo de voo.'), findsNothing);
    });

    testWidgets('sem aviso de força quando ela não bate com o voo', (
      tester,
    ) async {
      final forcasN = gerarSerieSalto(saltos: 2, ruidoN: 0);
      // 60 N a mais na propulsão do segundo salto, de 8,6 a 8,9 s.
      for (var indice = 8600; indice < 8900; indice++) {
        forcasN[indice] += 60;
      }

      await abrirResultado(tester, criarSessao(Exercicio.salto, forcasN));

      for (final titulo in metricasDoVoo) {
        expect(find.text(titulo), findsOneWidget, reason: titulo);
      }
      for (final titulo in metricasDaForca) {
        expect(find.text(titulo), findsNothing, reason: titulo);
      }
      expect(find.textContaining('não bateu com o tempo de voo'), findsNothing);
    });
  });
}

const metricasDoVoo = [
  'Altura do salto',
  'Altura média',
  'Velocidade de decolagem',
  'Potência estimada',
  'Índice de fadiga',
  'Tempo de voo',
];

/// Cartões escondidos por enquanto: o resultado mostra só o que vem do tempo
/// de voo.
const metricasDaForca = [
  'Massa corporal',
  'Potência média concêntrica',
  'Impulso concêntrico',
  'Tempo de frenagem',
  'RFD de frenagem',
];
