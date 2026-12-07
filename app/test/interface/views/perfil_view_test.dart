import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:samba_app/funcionalidades/perfil/aplicacao/perfil_atleta.dart';
import 'package:samba_app/interface/views/perfil_view.dart';

const _ana = DadosAtleta(
  nome: 'Ana',
  email: 'ana@exemplo.com',
  alturaCm: 175,
  pesoKg: 70.5,
);

/// A tela rola, mas os botões precisam estar visíveis para o toque.
void telaAlta(WidgetTester tester) {
  tester.view.physicalSize = const Size(800, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  group('PerfilView', () {
    testWidgets('mostra os dados do atleta com unidades', (tester) async {
      telaAlta(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: PerfilView(perfil: PerfilAtleta(dados: _ana)),
        ),
      );

      expect(find.text('Ana'), findsOneWidget);
      expect(find.text('ana@exemplo.com'), findsOneWidget);
      expect(find.text('175 cm'), findsOneWidget);
      expect(find.text('70,5 kg'), findsOneWidget);
    });

    testWidgets('sair volta ao login e limpa a pilha', (tester) async {
      telaAlta(tester);
      await tester.pumpWidget(
        MaterialApp(
          routes: {
            '/login': (contexto) => const Scaffold(body: Text('TELA LOGIN')),
          },
          home: PerfilView(perfil: PerfilAtleta()),
        ),
      );

      await tester.tap(find.text('Sair da Conta'));
      await tester.pumpAndSettle();

      expect(find.text('TELA LOGIN'), findsOneWidget);
    });

    testWidgets('editar abre a edição e mostra os novos dados ao salvar', (
      tester,
    ) async {
      telaAlta(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: PerfilView(perfil: PerfilAtleta(dados: _ana)),
        ),
      );

      await tester.tap(find.text('Editar dados'));
      await tester.pumpAndSettle();
      expect(find.text('Editar Perfil'), findsOneWidget);

      await tester.enterText(find.byType(TextField).at(0), 'Bruno');
      await tester.enterText(find.byType(TextField).at(3), '82,4');
      await tester.tap(find.text('Salvar alterações'));
      await tester.pumpAndSettle();

      expect(find.text('Editar Perfil'), findsNothing);
      expect(find.text('Bruno'), findsOneWidget);
      expect(find.text('Ana'), findsNothing);
      expect(find.text('82,4 kg'), findsOneWidget);
      expect(find.text('Dados atualizados'), findsOneWidget);
    });

    testWidgets('cancelar a edição não muda nada nem mostra aviso', (
      tester,
    ) async {
      telaAlta(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: PerfilView(perfil: PerfilAtleta(dados: _ana)),
        ),
      );

      await tester.tap(find.text('Editar dados'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).at(0), 'Bruno');
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();

      expect(find.text('Ana'), findsOneWidget);
      expect(find.text('Bruno'), findsNothing);
      expect(find.text('Dados atualizados'), findsNothing);
    });

    testWidgets('acompanha mudanças no perfil feitas por fora da tela', (
      tester,
    ) async {
      telaAlta(tester);
      final perfil = PerfilAtleta(dados: _ana);
      await tester.pumpWidget(MaterialApp(home: PerfilView(perfil: perfil)));

      perfil.atualizar(
        const DadosAtleta(
          nome: 'Carla',
          email: 'carla@exemplo.com',
          alturaCm: 168,
          pesoKg: 60,
        ),
      );
      await tester.pump();

      expect(find.text('Carla'), findsOneWidget);
      expect(find.text('168 cm'), findsOneWidget);
      expect(find.text('60 kg'), findsOneWidget);
    });
  });
}
