import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:samba_app/interface/views/perfil_view.dart';

import '../autenticacao_falsa.dart';

Future<void> abrirPerfil(WidgetTester tester, AutenticacaoFalsa auth) async {
  tester.view.physicalSize = const Size(800, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(home: PerfilView(autenticacao: auth)));
}

void main() {
  group('PerfilView', () {
    testWidgets('mostra os dados da conta com unidades', (tester) async {
      await abrirPerfil(
        tester,
        AutenticacaoFalsa(
          usuarioAtual: conta(
            metadados: {'nome': 'Ana', 'altura_cm': 175, 'peso_kg': 70.5},
          ),
        ),
      );

      expect(find.text('Ana'), findsOneWidget);
      expect(find.text('ana@exemplo.com'), findsOneWidget);
      expect(find.text('175 cm'), findsOneWidget);
      expect(find.text('70,5 kg'), findsOneWidget);
    });

    testWidgets('sair chama a operação de logout', (tester) async {
      final auth = AutenticacaoFalsa(usuarioAtual: conta());
      await abrirPerfil(tester, auth);

      await tester.tap(find.text('Sair da Conta'));
      await tester.pumpAndSettle();

      expect(auth.logouts, 1);
    });

    testWidgets('mostra os dados novos ao voltar da edição', (tester) async {
      final auth = AutenticacaoFalsa(
        usuarioAtual: conta(
          metadados: {'nome': 'Ana', 'altura_cm': 175, 'peso_kg': 70.5},
        ),
      );
      await abrirPerfil(tester, auth);

      await tester.tap(find.text('Editar dados'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).at(0), 'Bruno Lima');
      await tester.enterText(find.byType(TextField).at(1), '181');
      await tester.enterText(find.byType(TextField).at(2), '82,4');
      await tester.tap(find.text('Salvar alterações'));
      await tester.pumpAndSettle();

      expect(find.text('Perfil do Atleta'), findsOneWidget);
      expect(find.text('Bruno Lima'), findsOneWidget);
      expect(find.text('181 cm'), findsOneWidget);
      expect(find.text('82,4 kg'), findsOneWidget);
      expect(find.text('Dados atualizados'), findsOneWidget);
    });
  });
}
