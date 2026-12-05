import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:samba_app/funcionalidades/medicao/aplicacao/controlador_medicao.dart';
import 'package:samba_app/funcionalidades/medicao/dominio/exercicio.dart';
import 'package:samba_app/nucleo/aquisicao/fonte_forca_ble.dart';
import 'package:samba_app/nucleo/ble/conexao_equipamento.dart';
import 'package:samba_app/nucleo/modelos/amostra_forca.dart';

import '../ble/pacotes_firmware.dart';

class ConexaoEquipamentoFalsa implements ConexaoEquipamento {
  final _medicoes = StreamController<Uint8List>();
  final _estados = StreamController<Uint8List>();
  final comandos = <List<int>>[];
  Uint8List estadoAtual = estadoComStatus(0x0004);
  void Function(List<int> comando)? responder;
  bool desconectada = false;

  @override
  Stream<Uint8List> get medicoes => _medicoes.stream;

  @override
  Stream<Uint8List> get estados => _estados.stream;

  @override
  Stream<Uint8List> get baterias => Stream<Uint8List>.empty();

  @override
  Future<Uint8List> lerEstado() async => estadoAtual;

  @override
  Future<Uint8List?> lerBateria() async => null;

  @override
  Future<void> escreverControle(Uint8List comando) async {
    comandos.add(List.of(comando));
    responder?.call(comando);
  }

  @override
  Future<void> desconectar() async {
    desconectada = true;
  }

  @override
  Future<void> get encerrada => Completer<void>().future;

  void notificarMedicao(Uint8List pacote) => _medicoes.add(pacote);

  void notificarEstado(int status) {
    estadoAtual = estadoComStatus(status);
    _estados.add(estadoAtual);
  }

  void notificarEstadoBruto(Uint8List dados) => _estados.add(dados);

  void falhar(Object erro) => _medicoes.addError(erro);

  Future<void> encerrar() => _medicoes.close();
}

Future<void> aguardarEntregas() => Future<void>.delayed(Duration.zero);

/// No relógio falso, o cancelamento de uma assinatura conclui na zona real;
/// cada passo avança o relógio e deixa a zona real andar.
Future<void> avancar(
  WidgetTester tester, [
  Duration duracao = Duration.zero,
]) async {
  await tester.pump(duracao);
  await tester.runAsync(() => Future<void>.delayed(Duration.zero));
  await tester.pump();
}

Future<void> concluirNoRelogioFalso(
  WidgetTester tester,
  Future<void> futuro,
) async {
  var concluiu = false;
  unawaited(futuro.then((_) => concluiu = true));
  for (var passo = 0; passo < 100 && !concluiu; passo++) {
    await avancar(tester, const Duration(milliseconds: 10));
  }
  expect(concluiu, isTrue);
}

void main() {
  group('FonteForcaBle', () {
    late ConexaoEquipamentoFalsa conexao;
    late FonteForcaBle fonte;
    late List<AmostraForca> recebidas;
    late List<Object> erros;

    setUp(() {
      conexao = ConexaoEquipamentoFalsa();
      fonte = FonteForcaBle(
        conexao: conexao,
        tempoLimiteInicio: const Duration(milliseconds: 100),
        tempoSemProgresso: const Duration(milliseconds: 300),
        esperaPacotesAtrasados: const Duration(milliseconds: 40),
        tempoLimiteTara: const Duration(milliseconds: 100),
      );
      recebidas = [];
      erros = [];
      final assinatura = fonte.amostras.listen(
        recebidas.add,
        onError: erros.add,
      );
      addTearDown(assinatura.cancel);
    });

    void confirmarInicio() => conexao.responder = (comando) {
      if (comando.first == 0x01) conexao.notificarEstado(0x0024);
    };

    /// Responde ao START e ao STOP como a placa com a fila já vazia.
    void confirmarInicioEParada() => conexao.responder = (comando) {
      if (comando.first == 0x01) conexao.notificarEstado(0x0024);
      if (comando.first == 0x02) conexao.notificarEstado(0x0004);
    };

    test('usa os tempos padrão do protocolo', () {
      final padrao = FonteForcaBle(conexao: ConexaoEquipamentoFalsa());

      expect(padrao.tempoLimiteInicio, const Duration(seconds: 2));
      expect(padrao.tempoSemProgresso, const Duration(seconds: 5));
      expect(padrao.esperaPacotesAtrasados, const Duration(milliseconds: 200));
      expect(padrao.tempoLimiteTara, const Duration(seconds: 3));
    });

    test('decodifica os pacotes do firmware em amostras', () async {
      conexao.notificarMedicao(bytesHex(pacoteCompletoFirmware));
      conexao.notificarMedicao(bytesHex(pacoteParcialFirmware));
      await aguardarEntregas();

      expect(recebidas.map((amostra) => amostra.sequencia), [
        for (var indice = 0; indice < 26; indice++) indice,
      ]);
      expect(recebidas.first.forcaN, 0.12);
      expect(recebidas.last.timestampUs, 21458);
      expect(recebidas.last.forcaN, 56.21);
      expect(erros, isEmpty);
    });

    test('conta e ignora pacotes inválidos sem interromper o fluxo', () async {
      conexao.notificarMedicao(Uint8List.fromList([0x01, 0x00]));
      conexao.notificarMedicao(
        bytesHex(pacoteCompletoFirmware).sublist(0, 100),
      );
      conexao.notificarMedicao(bytesHex(pacoteCompletoFirmware));
      await aguardarEntregas();

      expect(fonte.pacotesInvalidos, 2);
      expect(recebidas, hasLength(20));
      expect(erros, isEmpty);
    });

    test('repassa como erro a falha e o fim da conexão', () async {
      final falha = Exception('Falha na notificação.');
      conexao.falhar(falha);
      await conexao.encerrar();
      await aguardarEntregas();

      expect(erros, hasLength(2));
      expect(erros.first, same(falha));
      expect(erros.last, isStateError);
    });

    test('inicia com START e espera a aquisição ligar', () async {
      confirmarInicio();

      await fonte.iniciar();
      await fonte.iniciar();

      expect(conexao.comandos, [
        [0x01],
      ]);
      expect(fonte.ultimoEstado!.aquisicaoEmAndamento, isTrue);
    });

    test('desliga o modo bruto antes do START', () async {
      conexao.estadoAtual = estadoComStatus(0x0014);
      confirmarInicio();

      await fonte.iniciar();

      expect(conexao.comandos, [
        [0x04, 0x00],
        [0x01],
      ]);
    });

    test('descarta a fila anterior e inicia só depois de ela acabar', () async {
      conexao.estadoAtual = estadoComStatus(0x0024);
      var filaEntregue = false;
      bool? startComFilaEntregue;
      conexao.responder = (comando) {
        if (comando.first == 0x02) {
          // Pacotes a cada 200 ms por 800 ms, mais que os 300 ms sem progresso,
          // e um atrasado 20 ms depois do bit desligado.
          for (final atrasoMs in [200, 400, 600, 820]) {
            Timer(
              Duration(milliseconds: atrasoMs),
              () => conexao.notificarMedicao(bytesHex(pacoteParcialFirmware)),
            );
          }
          Timer(const Duration(milliseconds: 800), () {
            filaEntregue = true;
            conexao.notificarEstado(0x0004);
          });
        }
        if (comando.first == 0x01) {
          startComFilaEntregue = filaEntregue;
          conexao.notificarEstado(0x0024);
        }
      };

      await fonte.iniciar();
      await aguardarEntregas();

      expect(startComFilaEntregue, isTrue);
      expect(conexao.comandos, [
        [0x02],
        [0x01],
      ]);
      expect(recebidas, isEmpty);
      expect(fonte.pacotesDescartadosAoIniciar, 4);
      expect(fonte.ultimoEstado!.aquisicaoEmAndamento, isTrue);

      conexao.notificarMedicao(bytesHex(pacoteCompletoFirmware));
      await aguardarEntregas();
      expect(recebidas, hasLength(20));
    });

    test('começa a sessão nova só com as amostras depois do START', () async {
      // Pacote da aquisição anterior, com a sequência 5000 em vez de 20.
      final pacoteAnterior = bytesHex(pacoteParcialFirmware)
        ..setRange(4, 8, [0x88, 0x13, 0x00, 0x00]);
      // O dispose do controlador ainda envia STOP; a referência local evita
      // que a resposta chegue à conexão do teste seguinte.
      final placa = conexao..estadoAtual = estadoComStatus(0x0024);
      placa.responder = (comando) {
        if (comando.first == 0x02) {
          placa.notificarMedicao(pacoteAnterior);
          Timer(
            const Duration(milliseconds: 30),
            () => placa.notificarEstado(0x0004),
          );
        }
        if (comando.first == 0x01) {
          placa.notificarEstado(0x0024);
          placa.notificarMedicao(bytesHex(pacoteCompletoFirmware));
        }
      };
      final controlador = ControladorMedicao(fonte: fonte);
      addTearDown(controlador.dispose);

      await controlador.iniciar(Exercicio.remada);
      await aguardarEntregas();

      expect(controlador.interrompida, isFalse);
      expect(controlador.estado, EstadoMedicao.medindo);
      expect(controlador.sessao!.amostras.map((amostra) => amostra.sequencia), [
        for (var indice = 0; indice < 20; indice++) indice,
      ]);
      expect(fonte.pacotesDescartadosAoIniciar, 1);
    });

    test('não inicia se a aquisição anterior não parar', () async {
      conexao.estadoAtual = estadoComStatus(0x0024);

      await expectLater(fonte.iniciar(), throwsA(isA<TimeoutException>()));
      expect(conexao.comandos, [
        [0x02],
      ]);
    });

    test('envia STOP e falha sem confirmação do início', () async {
      await expectLater(fonte.iniciar(), throwsA(isA<TimeoutException>()));

      expect(conexao.comandos, [
        [0x01],
        [0x02],
      ]);
    });

    testWidgets('espera a fila esvaziar devagar, sem limite total', (
      tester,
    ) async {
      final lenta = ConexaoEquipamentoFalsa();
      lenta.responder = (comando) {
        if (comando.first == 0x01) lenta.notificarEstado(0x0024);
      };
      final fonteLenta = FonteForcaBle(conexao: lenta);
      final chegadas = <AmostraForca>[];
      final assinatura = fonteLenta.amostras.listen(chegadas.add);
      await concluirNoRelogioFalso(tester, fonteLenta.iniciar());

      var concluiu = false;
      Object? falha;
      unawaited(
        fonteLenta.parar().then(
          (_) => concluiu = true,
          onError: (Object erro) => falha = erro,
        ),
      );
      // Um pacote a cada 2 s por 30 s, bem mais que os 5 s sem progresso.
      for (var pacote = 0; pacote < 15; pacote++) {
        await avancar(tester, const Duration(seconds: 2));
        lenta.notificarMedicao(bytesHex(pacoteParcialFirmware));
      }
      await avancar(tester);
      expect(concluiu, isFalse);

      lenta.notificarEstado(0x0004);
      await avancar(tester);
      await avancar(tester, const Duration(milliseconds: 200));

      expect(falha, isNull);
      expect(concluiu, isTrue);
      expect(chegadas, hasLength(90));
      expect(lenta.comandos, [
        [0x01],
        [0x02],
      ]);
      unawaited(assinatura.cancel());
    });

    testWidgets('falha ao parar sem progresso por mais que o tempo limite', (
      tester,
    ) async {
      final parada = ConexaoEquipamentoFalsa();
      parada.responder = (comando) {
        if (comando.first == 0x01) parada.notificarEstado(0x0024);
      };
      final fonteParada = FonteForcaBle(conexao: parada);
      await concluirNoRelogioFalso(tester, fonteParada.iniciar());

      Object? falha;
      unawaited(fonteParada.parar().catchError((Object erro) => falha = erro));
      await avancar(tester, const Duration(seconds: 4));
      parada.notificarMedicao(bytesHex(pacoteParcialFirmware));
      await avancar(tester, const Duration(milliseconds: 4900));
      // O pacote em 4 s reiniciou o limite: ele só vence em 9 s.
      expect(falha, isNull);

      await avancar(tester, const Duration(milliseconds: 200));
      await avancar(tester);
      expect(falha, isA<TimeoutException>());
    });

    test('conclui logo a parada com a fila já vazia', () async {
      confirmarInicioEParada();
      await fonte.iniciar();
      final relogio = Stopwatch()..start();

      await fonte.parar();

      // Só a espera de 40 ms por pacotes atrasados, longe dos 300 ms de limite.
      expect(relogio.elapsedMilliseconds, lessThan(150));
      expect(conexao.comandos.last, [0x02]);
      expect(erros, isEmpty);
    });

    test('aceita um pacote que chega logo depois do bit desligado', () async {
      conexao.responder = (comando) {
        if (comando.first == 0x01) conexao.notificarEstado(0x0024);
        if (comando.first == 0x02) {
          conexao.notificarEstado(0x0004);
          Timer(
            const Duration(milliseconds: 15),
            () => conexao.notificarMedicao(bytesHex(pacoteParcialFirmware)),
          );
        }
      };
      await fonte.iniciar();
      var recebidasAoConcluir = 0;

      await fonte.parar().then((_) => recebidasAoConcluir = recebidas.length);

      expect(recebidasAoConcluir, 6);
      expect(erros, isEmpty);
    });

    test('interrompe a sessão quando o equipamento para sozinho, com pacotes na fila', () async {
      confirmarInicio();
      final controlador = ControladorMedicao(fonte: fonte);
      addTearDown(controlador.dispose);
      await controlador.iniciar(Exercicio.remada);
      conexao.notificarMedicao(bytesHex(pacoteCompletoFirmware));
      conexao.notificarEstado(0x0004);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      conexao.notificarMedicao(bytesHex(pacoteParcialFirmware));
      await aguardarEntregas();

      expect(controlador.estado, EstadoMedicao.medindo);
      expect(controlador.sessao!.quantidadeAmostras, 26);

      await Future<void>.delayed(const Duration(milliseconds: 80));

      expect(controlador.estado, EstadoMedicao.finalizada);
      expect(controlador.interrompida, isTrue);
      expect(
        controlador.motivoInterrupcao,
        'O equipamento parou a medição sozinho.',
      );
      expect(controlador.sessao!.quantidadeAmostras, 26);
      expect(controlador.sessao!.finalizada, isTrue);
      expect(conexao.comandos, [
        [0x01],
      ]);
    });

    test('interrompe a sessão quando o equipamento para sozinho, sem pacotes pendentes', () async {
      confirmarInicio();
      final controlador = ControladorMedicao(fonte: fonte);
      addTearDown(controlador.dispose);
      await controlador.iniciar(Exercicio.remada);
      conexao.notificarMedicao(bytesHex(pacoteCompletoFirmware));
      await aguardarEntregas();
      conexao.notificarEstado(0x0004);
      await aguardarEntregas();

      expect(controlador.estado, EstadoMedicao.medindo);

      await Future<void>.delayed(const Duration(milliseconds: 80));

      expect(controlador.interrompida, isTrue);
      expect(
        controlador.motivoInterrupcao,
        'O equipamento parou a medição sozinho.',
      );
      expect(controlador.sessao!.quantidadeAmostras, 20);
      expect(erros, hasLength(1));
      expect(conexao.comandos, [
        [0x01],
      ]);
    });

    test('não interrompe a sessão na parada pedida pelo app', () async {
      conexao.responder = (comando) {
        if (comando.first == 0x01) conexao.notificarEstado(0x0024);
        if (comando.first == 0x02) {
          conexao.notificarMedicao(bytesHex(pacoteParcialFirmware));
          conexao.notificarEstado(0x0004);
        }
      };
      final controlador = ControladorMedicao(fonte: fonte);
      addTearDown(controlador.dispose);
      await controlador.iniciar(Exercicio.remada);
      conexao.notificarMedicao(bytesHex(pacoteCompletoFirmware));

      final sessao = await controlador.finalizar();
      await Future<void>.delayed(const Duration(milliseconds: 80));

      expect(controlador.interrompida, isFalse);
      expect(sessao.quantidadeAmostras, 26);
      expect(erros, isEmpty);
    });

    test('ignora o bit de aquisição desligado depois do STOP do app', () async {
      confirmarInicioEParada();
      await fonte.iniciar();
      await fonte.parar();
      conexao.notificarEstado(0x0004);
      await Future<void>.delayed(const Duration(milliseconds: 80));

      expect(erros, isEmpty);
      expect(conexao.comandos, [
        [0x01],
        [0x02],
      ]);
    });

    test('parar espera o encerramento da parada do equipamento', () async {
      confirmarInicio();
      await fonte.iniciar();
      conexao.notificarEstado(0x0004);
      await aguardarEntregas();
      final parada = fonte.parar();
      conexao.notificarMedicao(bytesHex(pacoteParcialFirmware));
      await parada;
      await aguardarEntregas();

      expect(recebidas, hasLength(6));
      expect(erros, hasLength(1));
      expect(conexao.comandos, [
        [0x01],
      ]);
    });

    test('tara esperando o bit de tara ligar e desligar', () async {
      var desligou = false;
      conexao.responder = (comando) {
        conexao.notificarEstado(0x0006);
        Timer(const Duration(milliseconds: 30), () {
          desligou = true;
          conexao.notificarEstado(0x0004);
        });
      };

      await fonte.tarar();

      expect(desligou, isTrue);
      expect(conexao.comandos, [
        [0x03],
      ]);
      expect(fonte.ultimoEstado!.taraEmAndamento, isFalse);
    });

    test('falha a tara se o bit de tara não desligar', () async {
      conexao.responder = (comando) => conexao.notificarEstado(0x0006);

      await expectLater(fonte.tarar(), throwsA(isA<TimeoutException>()));
    });

    test('expõe o último estado e ignora estados inválidos', () async {
      conexao.notificarEstado(0x0001);
      await aguardarEntregas();
      conexao.notificarEstadoBruto(Uint8List(5));
      await aguardarEntregas();

      expect(fonte.ultimoEstado!.saturacao, isTrue);
      expect(fonte.ultimoEstado!.taxaNominalHz, 1200);
    });

    test(
      'encerra o fluxo de amostras sem erro e sem fechar a conexão',
      () async {
        final fim = fonte.amostras.toList();
        await fonte.encerrar();

        expect(conexao.desconectada, isFalse);
        expect(await fim, isEmpty);
        expect(erros, isEmpty);
      },
    );
  });
}
