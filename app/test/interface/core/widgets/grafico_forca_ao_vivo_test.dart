import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:samba_app/interface/core/estado_alvo.dart';
import 'package:samba_app/interface/core/widgets/grafico_forca_ao_vivo.dart';

Widget app(EstadoAlvo estado) => MaterialApp(
  home: Scaffold(
    body: SizedBox(
      height: 320,
      child: GraficoForcaAoVivo(
        pontos: const [FlSpot(0, 0), FlSpot(1, 100), FlSpot(2, 250)],
        alvoN: 200,
        estadoAlvo: estado,
      ),
    ),
  ),
);

void main() {
  group('GraficoForcaAoVivo', () {
    testWidgets('abaixo do alvo não mostra selo', (tester) async {
      await tester.pumpWidget(app(EstadoAlvo.abaixo));

      expect(find.byType(LineChart), findsOneWidget);
      expect(find.text('Atingido'), findsNothing);
    });

    testWidgets('atingido mostra o selo Atingido', (tester) async {
      await tester.pumpWidget(app(EstadoAlvo.atingido));

      expect(find.text('Atingido'), findsOneWidget);
      expect(find.byIcon(Icons.check), findsOneWidget);
    });

    testWidgets('mantém o título junto do selo', (tester) async {
      await tester.pumpWidget(app(EstadoAlvo.atingido));

      expect(find.textContaining('Força × tempo'), findsOneWidget);
    });
  });
}
