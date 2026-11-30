import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:samba_app/interface/core/widgets/cartao_alvo.dart';

Widget app(CartaoAlvo cartao) => MaterialApp(
  home: Scaffold(body: Center(child: cartao)),
);

void main() {
  group('CartaoAlvo', () {
    testWidgets('sem alvo convida a definir um', (tester) async {
      await tester.pumpWidget(
        app(CartaoAlvo(alvoN: null, forcaN: 120, onTap: () {})),
      );

      expect(find.text('Definir força-alvo'), findsOneWidget);
      expect(find.textContaining('Alvo:'), findsNothing);
    });

    testWidgets('abaixo do alvo mostra o alvo e o progresso', (tester) async {
      await tester.pumpWidget(
        app(CartaoAlvo(alvoN: 200, forcaN: 120, onTap: () {})),
      );

      expect(find.text('Alvo: 200 N'), findsOneWidget);
      expect(find.text('60%'), findsOneWidget);
      expect(find.byIcon(Icons.flag), findsOneWidget);
    });

    testWidgets('sem força ainda mostra travessão', (tester) async {
      await tester.pumpWidget(
        app(CartaoAlvo(alvoN: 200, forcaN: null, onTap: () {})),
      );

      expect(find.text('Alvo: 200 N'), findsOneWidget);
      expect(find.text('—'), findsOneWidget);
    });

    testWidgets('atingido avisa com check', (tester) async {
      await tester.pumpWidget(
        app(CartaoAlvo(alvoN: 200, forcaN: 210, onTap: () {})),
      );

      expect(find.text('Alvo atingido · 200 N'), findsOneWidget);
      expect(find.text('105%'), findsOneWidget);
      expect(find.byIcon(Icons.check_circle), findsOneWidget);
    });

    testWidgets('bem acima do alvo continua atingido', (tester) async {
      await tester.pumpWidget(
        app(CartaoAlvo(alvoN: 200, forcaN: 394, onTap: () {})),
      );

      expect(find.text('Alvo atingido · 200 N'), findsOneWidget);
      expect(find.text('197%'), findsOneWidget);
      expect(find.byIcon(Icons.check_circle), findsOneWidget);
    });

    testWidgets('tocar no cartão chama onTap', (tester) async {
      var toques = 0;
      await tester.pumpWidget(
        app(CartaoAlvo(alvoN: 200, forcaN: 120, onTap: () => toques++)),
      );

      await tester.tap(find.text('Alvo: 200 N'));

      expect(toques, 1);
    });
  });
}
