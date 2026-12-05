import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:samba_app/funcionalidades/medicao/aplicacao/gerenciador_equipamento.dart';
import 'package:samba_app/interface/core/widgets/status_conexao.dart';

import '../../../nucleo/ble/pacotes_bateria.dart';
import '../../equipamento_falso.dart';

Future<void> abrirPainel(
  WidgetTester tester,
  GerenciadorEquipamento gerenciador,
) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (contexto) => TextButton(
            onPressed: () =>
                mostrarPainelConexao(contexto, gerenciador: gerenciador),
            child: const Text('abrir'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('abrir'));
  await tester.pumpAndSettle();
}

/// Deixa a operação assíncrona do gerenciador andar sem esperar uma animação
/// que não termina, como o indicador de carregamento.
///
/// A fonte BLE faz `await assinatura.cancel()` ao fim de cada espera, e esse
/// `await` só continua no laço de eventos real, fora do tempo simulado do
/// teste. O `runAsync` entre os `pump`s dá essa volta.
Future<void> avancar(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
  for (var volta = 0; volta < 3; volta++) {
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
  }
}

void main() {
  group('painel de conexão', () {
    late ConectorFalso conector;
    late GerenciadorEquipamento gerenciador;

    setUp(() {
      conector = ConectorFalso();
      gerenciador = GerenciadorEquipamento(conector: conector);
    });

    tearDown(() => gerenciador.dispose());

    testWidgets('procura, lista o equipamento e conecta ao tocar nele', (
      tester,
    ) async {
      await abrirPainel(tester, gerenciador);
      expect(find.text('Procurar equipamento'), findsOneWidget);
      expect(find.text('Tarar'), findsNothing);

      await tester.tap(find.text('Procurar equipamento'));
      await avancar(tester);

      expect(find.text('Toque no equipamento para conectar'), findsOneWidget);
      expect(find.textContaining('-55 dBm'), findsOneWidget);

      await tester.tap(find.textContaining('-55 dBm'));
      await avancar(tester);

      expect(gerenciador.estado, EstadoConexao.conectado);
      expect(find.text('Tarar'), findsOneWidget);
      expect(find.text('Desconectar'), findsOneWidget);
      // O equipamento do teste está sem calibração com massas.
      expect(find.textContaining('Calibração de fábrica'), findsOneWidget);
    });

    testWidgets('mostra a carga da bateria lida do equipamento', (
      tester,
    ) async {
      final conector = ConectorFalso(bateria: pacoteBateria(cargaPct: 62));
      final gerenciador = GerenciadorEquipamento(conector: conector);
      addTearDown(gerenciador.dispose);
      await abrirPainel(tester, gerenciador);
      await tester.tap(find.text('Procurar equipamento'));
      await avancar(tester);
      await tester.tap(find.textContaining('-55 dBm'));
      await avancar(tester);

      expect(find.text('62%'), findsOneWidget);

      conector.conexoes.single.notificarBateria(pacoteBateria(cargaPct: 18));
      await avancar(tester);

      expect(find.text('18%'), findsOneWidget);
      expect(find.text('62%'), findsNothing);
    });

    testWidgets('sem leitura de bateria não mostra percentual', (tester) async {
      await abrirPainel(tester, gerenciador);
      await tester.tap(find.text('Procurar equipamento'));
      await avancar(tester);
      await tester.tap(find.textContaining('-55 dBm'));
      await avancar(tester);

      expect(gerenciador.estado, EstadoConexao.conectado);
      expect(find.textContaining('%'), findsNothing);
    });

    testWidgets('placa no USB, sem bateria, não mostra percentual', (
      tester,
    ) async {
      final gerenciador = GerenciadorEquipamento(
        conector: ConectorFalso(
          bateria: pacoteBateria(flags: bitInaOk | bitSemBateria, cargaPct: 50),
        ),
      );
      addTearDown(gerenciador.dispose);
      await abrirPainel(tester, gerenciador);
      await tester.tap(find.text('Procurar equipamento'));
      await avancar(tester);
      await tester.tap(find.textContaining('-55 dBm'));
      await avancar(tester);

      expect(gerenciador.estado, EstadoConexao.conectado);
      expect(find.textContaining('%'), findsNothing);
    });

    testWidgets('tarar envia o comando de tara ao equipamento', (tester) async {
      await abrirPainel(tester, gerenciador);
      await tester.tap(find.text('Procurar equipamento'));
      await avancar(tester);
      await tester.tap(find.textContaining('-55 dBm'));
      await avancar(tester);

      await tester.tap(find.text('Tarar'));
      await avancar(tester);

      expect(conector.conexoes.single.comandos, [
        [0x03],
      ]);
      expect(find.text('Tarar'), findsOneWidget);
    });

    testWidgets('desconectar volta para a busca', (tester) async {
      await abrirPainel(tester, gerenciador);
      await tester.tap(find.text('Procurar equipamento'));
      await avancar(tester);
      await tester.tap(find.textContaining('-55 dBm'));
      await avancar(tester);

      await tester.tap(find.text('Desconectar'));
      await avancar(tester);

      expect(gerenciador.estado, EstadoConexao.desconectado);
      expect(find.text('Tarar'), findsNothing);
      expect(find.text('Procurar novamente'), findsOneWidget);
    });

    testWidgets('mostra a mensagem quando a busca falha', (tester) async {
      conector.erroAoProcurar = StateError('O Bluetooth está desligado.');
      await abrirPainel(tester, gerenciador);

      await tester.tap(find.text('Procurar equipamento'));
      await avancar(tester);

      expect(find.text('O Bluetooth está desligado.'), findsOneWidget);
      expect(gerenciador.estado, EstadoConexao.desconectado);
    });

    testWidgets('mostra o interruptor dos dados simulados na depuração', (
      tester,
    ) async {
      await abrirPainel(tester, gerenciador);

      // Os testes rodam no modo de depuração; na versão de entrega o
      // interruptor some e o gerenciador recusa o modo simulado.
      expect(kDebugMode, isTrue);
      expect(find.text('Usar dados simulados'), findsOneWidget);
      expect(find.byType(Switch), findsOneWidget);
    });

    testWidgets('o interruptor liga os dados simulados', (tester) async {
      await abrirPainel(tester, gerenciador);
      expect(find.text('Procurar equipamento'), findsOneWidget);

      await tester.tap(find.byType(Switch));
      await tester.pump();

      expect(gerenciador.modo, ModoAquisicao.simulado);
      expect(find.text('Procurar equipamento'), findsNothing);
      expect(find.textContaining('dados gerados'), findsOneWidget);
    });
  });

  group('PilulaConexao', () {
    testWidgets('acompanha a conexão e os dados simulados', (tester) async {
      final gerenciador = GerenciadorEquipamento(conector: ConectorFalso());
      addTearDown(gerenciador.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: PilulaConexao(gerenciador: gerenciador)),
        ),
      );
      expect(find.text('Equipamento desconectado'), findsOneWidget);

      gerenciador.modo = ModoAquisicao.simulado;
      await tester.pump();
      expect(find.text('Dados simulados'), findsOneWidget);

      gerenciador.modo = ModoAquisicao.bluetooth;
      await conectarEquipamento(tester, gerenciador);
      expect(find.text('SAMBA'), findsOneWidget);
    });
  });
}
