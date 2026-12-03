import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:samba_app/funcionalidades/medicao/aplicacao/gerenciador_equipamento.dart';
import 'package:samba_app/funcionalidades/medicao/dominio/exercicio.dart';
import 'package:samba_app/interface/views/teste_view.dart';

import '../equipamento_falso.dart';

void main() {
  group('TesteView', () {
    Object? argumentoMedicao;

    Future<GerenciadorEquipamento> abrir(
      WidgetTester tester, {
      ConectorFalso? conector,
      ModoAquisicao modo = ModoAquisicao.bluetooth,
    }) async {
      argumentoMedicao = null;
      final gerenciador = GerenciadorEquipamento(
        conector: conector ?? ConectorFalso(),
        modo: modo,
      );
      addTearDown(gerenciador.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: TesteView(gerenciador: gerenciador),
          onGenerateRoute: (configuracao) {
            argumentoMedicao = configuracao.arguments;
            return MaterialPageRoute<void>(
              settings: configuracao,
              builder: (contexto) => const Text('medindo'),
            );
          },
        ),
      );
      return gerenciador;
    }

    testWidgets('oferece só remada, extensora e salto vertical', (
      tester,
    ) async {
      await abrir(tester, modo: ModoAquisicao.simulado);

      expect(find.text('Remada'), findsOneWidget);
      expect(find.text('Extensora'), findsOneWidget);
      expect(find.text('Salto Vertical'), findsOneWidget);
      expect(find.text('Levantamento Terra'), findsNothing);
    });

    testWidgets('sem equipamento, Iniciar abre o painel e avisa', (
      tester,
    ) async {
      await abrir(tester);

      await tester.tap(find.text('Iniciar Medição'));
      await tester.pumpAndSettle();

      expect(find.text('Conecte o equipamento para iniciar'), findsOneWidget);
      expect(find.text('Procurar equipamento'), findsOneWidget);
      expect(argumentoMedicao, isNull);
    });

    testWidgets('com dados simulados, Iniciar vai direto para a medição', (
      tester,
    ) async {
      await abrir(tester, modo: ModoAquisicao.simulado);
      expect(find.text('Dados simulados'), findsOneWidget);

      await tester.tap(find.text('Iniciar Medição'));
      await tester.pumpAndSettle();

      expect(find.text('medindo'), findsOneWidget);
      expect(argumentoMedicao, Exercicio.remada);
    });

    testWidgets('a modalidade escolhida segue para a medição', (tester) async {
      await abrir(tester, modo: ModoAquisicao.simulado);

      await tester.tap(find.text('Salto Vertical'));
      await tester.pump();
      await tester.tap(find.text('Iniciar Medição'));
      await tester.pumpAndSettle();

      expect(argumentoMedicao, Exercicio.salto);
    });

    testWidgets('com o equipamento conectado, Iniciar vai para a medição', (
      tester,
    ) async {
      final gerenciador = await abrir(tester);
      await conectarEquipamento(tester, gerenciador);
      expect(find.text('SAMBA'), findsOneWidget);

      await tester.tap(find.text('Extensora'));
      await tester.pump();
      await tester.tap(find.text('Iniciar Medição'));
      await tester.pumpAndSettle();

      expect(find.text('medindo'), findsOneWidget);
      expect(argumentoMedicao, Exercicio.extensora);
    });

    testWidgets('avisa da falha no conversor e da falta de calibração', (
      tester,
    ) async {
      final gerenciador = await abrir(
        tester,
        conector: ConectorFalso(status: 0x000C),
      );
      expect(find.textContaining('Falha no conversor'), findsNothing);

      await conectarEquipamento(tester, gerenciador);

      expect(find.textContaining('Falha no conversor'), findsOneWidget);
      expect(find.textContaining('Calibração de fábrica'), findsOneWidget);
    });
  });
}
