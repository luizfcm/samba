import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:samba_app/interface/views/perfil_view.dart';

void main() {
  group('PerfilView', () {
    testWidgets('mostra os dados do atleta com unidades', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: PerfilView(
            nome: 'Ana',
            email: 'ana@exemplo.com',
            alturaCm: 175,
            pesoKg: 70.5,
            aoSair: () async {},
          ),
        ),
      );

      expect(find.text('Ana'), findsOneWidget);
      expect(find.text('ana@exemplo.com'), findsOneWidget);
      expect(find.text('175 cm'), findsOneWidget);
      expect(find.text('70,5 kg'), findsOneWidget);
    });

    testWidgets('sair chama a operação de logout', (tester) async {
      var chamadas = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: PerfilView(
            email: 'ana@exemplo.com',
            aoSair: () async {
              chamadas++;
            },
          ),
        ),
      );

      await tester.tap(find.text('Sair da Conta'));
      await tester.pumpAndSettle();

      expect(chamadas, 1);
    });
  });
}
