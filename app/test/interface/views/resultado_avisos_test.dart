import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:samba_app/funcionalidades/medicao/dominio/exercicio.dart';
import 'package:samba_app/funcionalidades/medicao/dominio/sessao_medicao.dart';
import 'package:samba_app/interface/views/resultado_view.dart';
import 'package:samba_app/nucleo/aquisicao/series_simuladas.dart';
import 'package:samba_app/nucleo/modelos/amostra_forca.dart';
import 'package:samba_app/nucleo/persistencia/banco_local.dart';

SessaoMedicao criarSessao() {
  final forcasN = gerarSerieIsometria(ruidoN: 0);
  final sessao = SessaoMedicao(
    exercicio: Exercicio.remada,
    inicio: DateTime.utc(2026, 11, 29, 10),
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
  sessao.finalizar(termino: DateTime.utc(2026, 11, 29, 10, 2));
  return sessao;
}

Future<void> abrirResultado(
  WidgetTester tester,
  Map<String, dynamic> argumentos,
) async {
  await tester.pumpWidget(
    MaterialApp(
      routes: {
        '/resultado': (contexto) =>
            ResultadoView(banco: BancoLocal(usuarioAtual: () => 'atleta-a')),
      },
      home: Builder(
        builder: (contexto) => TextButton(
          onPressed: () => Navigator.pushNamed(
            contexto,
            '/resultado',
            arguments: {'usuarioDaSessao': 'atleta-a', ...argumentos},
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
  group('ResultadoView: avisos do equipamento', () {
    testWidgets('mostra os avisos recebidos da medição', (tester) async {
      await abrirResultado(tester, {
        'sessao': criarSessao(),
        'forcaAlvoN': null,
        'amostrasSaturadas': 5,
        'amostrasComErroAdc': 2,
        'semCalibracao': true,
        'motivoInterrupcao': 'O equipamento desconectou.',
        'avisoFinalizacao': null,
      });

      expect(find.textContaining('O pico foi cortado'), findsOneWidget);
      expect(find.textContaining('2 amostras com erro'), findsOneWidget);
      expect(find.textContaining('sem calibração'), findsOneWidget);
      expect(find.textContaining('resultado parcial'), findsOneWidget);
      expect(find.text('Força de Pico'), findsOneWidget);
    });

    testWidgets('sem avisos, a sessão do histórico abre limpa', (tester) async {
      await abrirResultado(tester, {
        'sessao': criarSessao(),
        'somenteLeitura': true,
      });

      expect(find.textContaining('O pico foi cortado'), findsNothing);
      expect(find.textContaining('erro no conversor'), findsNothing);
      expect(find.textContaining('sem calibração'), findsNothing);
      expect(find.text('Força de Pico'), findsOneWidget);
    });
  });
}
