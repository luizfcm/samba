import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:samba_app/funcionalidades/medicao/aplicacao/gerenciador_equipamento.dart';
import 'package:samba_app/funcionalidades/medicao/dominio/exercicio.dart';
import 'package:samba_app/funcionalidades/medicao/dominio/sessao_medicao.dart';
import 'package:samba_app/interface/views/medicao_view.dart';

import '../equipamento_falso.dart';

/// A fonte BLE faz `await assinatura.cancel()` ao fim de cada espera (início,
/// tara), e esse `await` só continua no laço de eventos real, fora do tempo
/// simulado do teste. O `runAsync` entre os `pump`s dá essa volta.
Future<void> assentar(WidgetTester tester) async {
  for (var volta = 0; volta < 4; volta++) {
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
  }
}

void main() {
  group('MedicaoView', () {
    Object? argumentoResultado;

    /// Home com um botão que abre a medição; a rota do resultado só guarda os
    /// argumentos recebidos.
    Future<void> abrirMedicao(
      WidgetTester tester,
      GerenciadorEquipamento gerenciador, {
      String? Function()? usuarioAtual,
    }) async {
      argumentoResultado = null;
      await tester.pumpWidget(
        MaterialApp(
          routes: {
            '/medicao': (contexto) => MedicaoView(
              gerenciador: gerenciador,
              usuarioAtual: usuarioAtual ?? () => 'atleta-a',
            ),
          },
          onGenerateRoute: (configuracao) {
            argumentoResultado = configuracao.arguments;
            return MaterialPageRoute(builder: (contexto) => const Text('fim'));
          },
          home: Builder(
            builder: (contexto) => TextButton(
              onPressed: () => Navigator.pushNamed(
                contexto,
                '/medicao',
                arguments: Exercicio.remada,
              ),
              child: const Text('abrir'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('abrir'));
      await tester.pump();
    }

    testWidgets('mostra as amostras e entrega a sessão finalizada', (
      tester,
    ) async {
      final gerenciador = GerenciadorEquipamento(
        conector: ConectorFalso(),
        modo: ModoAquisicao.simulado,
      );
      addTearDown(gerenciador.dispose);
      await abrirMedicao(tester, gerenciador);
      for (var passo = 0; passo < 3; passo++) {
        await tester.pump(const Duration(milliseconds: 500));
      }

      // Em 1,5 s chegam 1,5 s de dados; a tela atualiza a cada 200 ms.
      expect(find.text('00:01'), findsOneWidget);
      expect(find.textContaining('amostras recebidas'), findsOneWidget);
      expect(find.text('0 amostras recebidas'), findsNothing);
      expect(find.byType(LineChart), findsOneWidget);
      expect(find.text('Definir força-alvo'), findsOneWidget);

      await tester.tap(find.text('Finalizar Medição'));
      // O cancelamento da assinatura conclui fora do tempo simulado do teste.
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();

      expect(find.text('fim'), findsOneWidget);
      final argumentos = argumentoResultado as Map;
      final sessao = argumentos['sessao'] as SessaoMedicao;
      expect(sessao.finalizada, isTrue);
      expect(sessao.exercicio, Exercicio.remada);
      expect(sessao.quantidadeAmostras, greaterThan(0));
      expect(argumentos['usuarioDaSessao'], 'atleta-a');
      expect(argumentos['motivoInterrupcao'], isNull);
      expect(argumentos['semCalibracao'], isFalse);
    });

    testWidgets('não encaminha a medição após troca de conta', (tester) async {
      var usuario = 'atleta-a';
      final gerenciador = GerenciadorEquipamento(
        conector: ConectorFalso(),
        modo: ModoAquisicao.simulado,
      );
      addTearDown(gerenciador.dispose);
      await abrirMedicao(tester, gerenciador, usuarioAtual: () => usuario);
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.text('Finalizar Medição'));
      usuario = 'atleta-b';
      await assentar(tester);
      await tester.pumpAndSettle();
      expect(find.text('fim'), findsNothing);
      expect(argumentoResultado, isNull);
    });

    testWidgets('sem equipamento conectado, mostra o erro e deixa voltar', (
      tester,
    ) async {
      final gerenciador = GerenciadorEquipamento(conector: ConectorFalso());
      addTearDown(gerenciador.dispose);
      await abrirMedicao(tester, gerenciador);
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Não foi possível iniciar a medição'), findsOneWidget);
      expect(
        find.textContaining('Nenhum equipamento conectado'),
        findsOneWidget,
      );
      expect(find.text('Tentar novamente'), findsOneWidget);
      expect(find.text('Conexão do equipamento'), findsOneWidget);
      expect(find.text('Finalizar Medição'), findsNothing);

      await tester.tap(find.text('Voltar'));
      await tester.pumpAndSettle();

      expect(find.text('abrir'), findsOneWidget);
    });

    testWidgets('mostra o erro quando o equipamento não confirma o início', (
      tester,
    ) async {
      final conector = ConectorFalso()..responderAoStart = false;
      final gerenciador = GerenciadorEquipamento(conector: conector);
      addTearDown(gerenciador.dispose);
      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
      await conectarEquipamento(tester, gerenciador);

      await abrirMedicao(tester, gerenciador);
      await tester.pump(const Duration(milliseconds: 100));

      // Esperando a confirmação do equipamento, que nunca vem.
      expect(find.text('Iniciando aquisição...'), findsOneWidget);

      await tester.pump(const Duration(seconds: 3));
      await assentar(tester);
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Não foi possível iniciar a medição'), findsOneWidget);
      expect(
        find.text('O equipamento não confirmou o início da aquisição.'),
        findsOneWidget,
      );
    });

    testWidgets('mostra o motivo quando o equipamento desconecta e deixa ver '
        'o resultado parcial', (tester) async {
      final conector = ConectorFalso();
      final gerenciador = GerenciadorEquipamento(conector: conector);
      addTearDown(gerenciador.dispose);
      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
      await conectarEquipamento(tester, gerenciador);

      await abrirMedicao(tester, gerenciador);
      await tester.pump(const Duration(milliseconds: 300));
      await assentar(tester);
      expect(find.textContaining('amostras recebidas'), findsOneWidget);
      expect(find.text('Medição interrompida'), findsNothing);

      conector.conexoes.single.cair();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await assentar(tester);

      expect(find.text('Medição interrompida'), findsOneWidget);
      expect(find.text('O equipamento desconectou.'), findsOneWidget);
      expect(find.text('Medir novamente'), findsOneWidget);

      await tester.tap(find.text('Ver resultado parcial'));
      await tester.pumpAndSettle();

      expect(find.text('fim'), findsOneWidget);
      final argumentos = argumentoResultado as Map;
      expect(argumentos['motivoInterrupcao'], 'O equipamento desconectou.');
      expect(argumentos['semCalibracao'], isTrue);
      final sessao = argumentos['sessao'] as SessaoMedicao;
      expect(sessao.finalizada, isTrue);
      expect(sessao.quantidadeAmostras, greaterThan(0));
    });
  });
}
