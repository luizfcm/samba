import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:samba_app/funcionalidades/medicao/aplicacao/gerenciador_equipamento.dart';
import 'package:samba_app/nucleo/ble/conexao_equipamento.dart';

import '../nucleo/ble/pacotes_firmware.dart';

/// Equipamento, conexão e conector de mentira para os testes das telas:
/// respondem como o firmware (START, STOP e tara) sem Bluetooth.
class EquipamentoFalso implements EquipamentoEncontrado {
  @override
  String get nome => 'SAMBA';

  @override
  String get identificador => 'AA:BB:CC:DD:EE:FF';

  @override
  int get rssiDbm => -55;
}

class ConexaoFalsa implements ConexaoEquipamento {
  ConexaoFalsa({int status = 0x0004, this.responderAoStart = true})
    : estadoAtual = estadoComStatus(status);

  final _medicoes = StreamController<Uint8List>.broadcast();
  final _estados = StreamController<Uint8List>.broadcast();
  final _fim = Completer<void>();
  final comandos = <List<int>>[];
  Uint8List estadoAtual;

  /// Falso para simular o equipamento que não confirma o início.
  bool responderAoStart;

  @override
  Stream<Uint8List> get medicoes => _medicoes.stream;

  @override
  Stream<Uint8List> get estados => _estados.stream;

  @override
  Future<void> get encerrada => _fim.future;

  @override
  Future<Uint8List> lerEstado() async => estadoAtual;

  @override
  Future<void> escreverControle(Uint8List comando) async {
    comandos.add(List.of(comando));
    switch (comando.first) {
      case 0x01:
        if (!responderAoStart) return;
        notificarEstado(0x0024);
        notificarMedicao(bytesHex(pacoteCompletoFirmware));
      case 0x02:
        notificarEstado(0x0004);
      case 0x03:
        notificarEstado(0x0006);
        Timer(const Duration(milliseconds: 10), () => notificarEstado(0x0004));
    }
  }

  @override
  Future<void> desconectar() => _terminar();

  void notificarEstado(int status) {
    estadoAtual = estadoComStatus(status);
    _estados.add(estadoAtual);
  }

  void notificarMedicao(Uint8List pacote) => _medicoes.add(pacote);

  /// O equipamento some no meio da medição.
  Future<void> cair() async {
    _medicoes.addError(StateError('O equipamento desconectou.'));
    await _terminar();
  }

  Future<void> _terminar() async {
    if (_fim.isCompleted) return;
    await _medicoes.close();
    await _estados.close();
    _fim.complete();
  }
}

class ConectorFalso implements ConectorEquipamento {
  ConectorFalso({this.status = 0x0004});

  /// Status que o equipamento tem ao conectar; 0x0004 é "sem calibração".
  final int status;
  final conexoes = <ConexaoFalsa>[];
  bool responderAoStart = true;
  Object? erroAoProcurar;

  @override
  Future<List<EquipamentoEncontrado>> procurar({
    Duration tempoLimite = const Duration(seconds: 5),
  }) async {
    if (erroAoProcurar case final erro?) throw erro;
    return [EquipamentoFalso()];
  }

  @override
  Future<ConexaoEquipamento> conectar(EquipamentoEncontrado equipamento) async {
    final conexao = ConexaoFalsa(
      status: status,
      responderAoStart: responderAoStart,
    );
    conexoes.add(conexao);
    return conexao;
  }
}

/// Procura e conecta sem passar pela interface. Roda no tempo simulado do
/// teste, então a conexão só avança com os `pump`s.
Future<void> conectarEquipamento(
  WidgetTester tester,
  GerenciadorEquipamento gerenciador,
) async {
  unawaited(() async {
    final encontrados = await gerenciador.procurar();
    await gerenciador.conectar(encontrados.single);
  }());
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
  expect(gerenciador.estado, EstadoConexao.conectado);
}
