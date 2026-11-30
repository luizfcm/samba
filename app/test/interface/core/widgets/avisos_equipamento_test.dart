import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:samba_app/interface/core/widgets/avisos_equipamento.dart';
import 'package:samba_app/nucleo/ble/estado_equipamento.dart';

import '../../../nucleo/ble/pacotes_firmware.dart';

EstadoEquipamento estadoCom(int status) =>
    EstadoEquipamento.decodificar(estadoComStatus(status));

Future<void> mostrar(WidgetTester tester, Widget aviso) =>
    tester.pumpWidget(MaterialApp(home: Scaffold(body: aviso)));

void main() {
  group('AvisosEquipamento', () {
    testWidgets('falha no conversor é um aviso forte', (tester) async {
      await mostrar(tester, AvisosEquipamento(estado: estadoCom(0x0008)));

      expect(find.textContaining('Falha no conversor'), findsOneWidget);
      expect(find.textContaining('não é confiável'), findsOneWidget);
    });

    testWidgets('sem calibração é um aviso discreto', (tester) async {
      await mostrar(tester, AvisosEquipamento(estado: estadoCom(0x0004)));

      expect(find.textContaining('Calibração de fábrica'), findsOneWidget);
      expect(find.textContaining('Falha no conversor'), findsNothing);
    });

    testWidgets('mostra Tarando… enquanto a tara está em andamento', (
      tester,
    ) async {
      await mostrar(tester, AvisosEquipamento(estado: estadoCom(0x0002)));

      expect(find.text('Tarando…'), findsOneWidget);
    });

    testWidgets('mostra todos os avisos ao mesmo tempo', (tester) async {
      await mostrar(tester, AvisosEquipamento(estado: estadoCom(0x000C)));

      expect(find.textContaining('Falha no conversor'), findsOneWidget);
      expect(find.textContaining('Calibração de fábrica'), findsOneWidget);
    });

    testWidgets('modo bruto e estado desconhecido não geram aviso', (
      tester,
    ) async {
      await mostrar(tester, AvisosEquipamento(estado: estadoCom(0x0010)));
      expect(find.byType(Text), findsNothing);

      await mostrar(tester, const AvisosEquipamento(estado: null));
      expect(find.byType(Text), findsNothing);
    });
  });

  group('AvisosResultado', () {
    testWidgets('sem nada a avisar, não mostra nada', (tester) async {
      await mostrar(tester, const AvisosResultado());

      expect(find.byType(Text), findsNothing);
    });

    testWidgets('avisa de saturação e de erro no conversor com a contagem', (
      tester,
    ) async {
      await mostrar(
        tester,
        const AvisosResultado(amostrasSaturadas: 5, amostrasComErroAdc: 1),
      );

      expect(find.textContaining('em 5 amostras'), findsOneWidget);
      expect(find.textContaining('O pico foi cortado'), findsOneWidget);
      expect(find.textContaining('1 amostra com erro'), findsOneWidget);
    });

    testWidgets('mostra o motivo da interrupção e a calibração', (
      tester,
    ) async {
      await mostrar(
        tester,
        const AvisosResultado(
          semCalibracao: true,
          motivoInterrupcao: 'O equipamento desconectou.',
        ),
      );

      expect(
        find.textContaining('O equipamento desconectou. Este é o resultado'),
        findsOneWidget,
      );
      expect(find.textContaining('sem calibração'), findsOneWidget);
    });
  });
}
