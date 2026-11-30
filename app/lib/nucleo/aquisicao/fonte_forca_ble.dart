import 'dart:async';
import 'dart:typed_data';

import '../ble/conexao_equipamento.dart';
import '../ble/estado_equipamento.dart';
import '../ble/pacote_medicao.dart';
import '../modelos/amostra_forca.dart';
import 'fonte_forca.dart';

/// Fonte do equipamento pelo protocolo BLE v2. Pacotes inválidos são contados
/// e ignorados; erro ou fim do fluxo de medições, ou a aquisição desligada
/// pelo equipamento sem STOP do app, vira erro em [amostras].
class FonteForcaBle implements FonteForca {
  FonteForcaBle({
    required this._conexao,
    this.tempoLimiteInicio = const Duration(seconds: 2),
    this.tempoSemProgresso = const Duration(seconds: 5),
    this.esperaPacotesAtrasados = const Duration(milliseconds: 200),
    this.tempoLimiteTara = const Duration(seconds: 3),
  }) {
    _assinaturaMedicoes = _conexao.medicoes.listen(
      _receberPacote,
      onError: _amostras.addError,
      onDone: () => _amostras.addError(
        StateError('A conexão com o equipamento foi encerrada.'),
      ),
    );
    _assinaturaEstados = _conexao.estados.listen(
      _receberEstado,
      onError: (Object _) {},
    );
  }

  static const _start = [0x01];
  static const _stop = [0x02];
  static const _tare = [0x03];
  static const _desligarModoBruto = [0x04, 0x00];

  final ConexaoEquipamento _conexao;
  final Duration tempoLimiteInicio;

  /// Na espera pelo fim da fila, o limite reinicia a cada pacote ou Estado; não
  /// há limite total, porque a fila pode levar dezenas de segundos.
  final Duration tempoSemProgresso;

  /// Depois do bit de aquisição desligado, pacotes ainda são aceitos por esse
  /// tempo, caso as notificações das duas características cheguem fora de ordem.
  final Duration esperaPacotesAtrasados;
  final Duration tempoLimiteTara;
  final _amostras = StreamController<AmostraForca>.broadcast();
  final _estados = StreamController<EstadoEquipamento>.broadcast();
  late final StreamSubscription<Uint8List> _assinaturaMedicoes;
  late final StreamSubscription<Uint8List> _assinaturaEstados;
  EstadoEquipamento? _ultimoEstado;
  int _pacotesInvalidos = 0;
  int _pacotesDescartadosAoIniciar = 0;
  bool _descartandoPacotes = false;
  bool _adquirindo = false;
  Future<void>? _paradaDoEquipamento;
  void Function()? _aoProgredir;

  EstadoEquipamento? get ultimoEstado => _ultimoEstado;
  int get pacotesInvalidos => _pacotesInvalidos;

  /// Pacotes da aquisição anterior descartados no último [iniciar].
  int get pacotesDescartadosAoIniciar => _pacotesDescartadosAoIniciar;

  @override
  Stream<AmostraForca> get amostras => _amostras.stream;

  /// Cada Estado válido notificado pelo equipamento.
  Stream<EstadoEquipamento> get estados => _estados.stream;

  /// Desliga o modo bruto, se estiver ligado, e espera o bit de aquisição em
  /// andamento; sem confirmação, envia STOP e lança [TimeoutException]. Se o
  /// equipamento já estiver adquirindo, para e espera o fim da fila antes,
  /// descartando os pacotes dela: só os enviados depois do START chegam.
  @override
  Future<void> iniciar() async {
    if (_adquirindo) return;

    _pacotesDescartadosAoIniciar = 0;
    final estado = EstadoEquipamento.decodificar(await _conexao.lerEstado());
    _ultimoEstado = estado;
    _descartandoPacotes = estado.aquisicaoEmAndamento;
    try {
      if (estado.aquisicaoEmAndamento) {
        await _pararEAguardarFila(
          'O equipamento não parou a aquisição anterior.',
        );
      }
      if (estado.modoBruto) await _enviar(_desligarModoBruto);
    } finally {
      _descartandoPacotes = false;
    }

    try {
      await _enviarEAguardar(
        _start,
        (estado) => estado.aquisicaoEmAndamento,
        tempoLimiteInicio,
        'O equipamento não confirmou o início da aquisição.',
      );
    } on TimeoutException {
      _enviar(_stop).ignore();
      rethrow;
    }
    _adquirindo = true;
  }

  /// Envia STOP e conclui quando o equipamento entregar o último pacote da
  /// fila; lança [TimeoutException] só se ficar [tempoSemProgresso] sem pacote
  /// nem Estado. Depois de uma parada pelo próprio equipamento, só espera ela.
  @override
  Future<void> parar() async {
    if (!_adquirindo) {
      await _paradaDoEquipamento;
      return;
    }
    _adquirindo = false;
    await _pararEAguardarFila('O equipamento não terminou de entregar a fila.');
  }

  /// O bit de aquisição só desliga depois do último pacote da fila. Os Estados
  /// são assinados antes do STOP para não perder um desligamento rápido.
  Future<void> _pararEAguardarFila(String mensagem) async {
    final fim = Completer<void>();
    Timer? limite;
    void reiniciarLimite() {
      limite?.cancel();
      limite = Timer(tempoSemProgresso, () {
        if (!fim.isCompleted) {
          fim.completeError(TimeoutException(mensagem, tempoSemProgresso));
        }
      });
    }

    final assinatura = _estados.stream.listen((estado) {
      if (!fim.isCompleted && !estado.aquisicaoEmAndamento) fim.complete();
    });
    _aoProgredir = reiniciarLimite;
    reiniciarLimite();
    try {
      await _enviar(_stop);
      await fim.future;
    } finally {
      limite?.cancel();
      _aoProgredir = null;
      await assinatura.cancel();
    }
    await Future<void>.delayed(esperaPacotesAtrasados);
  }

  /// Espera o bit de tara ligar e depois desligar.
  @override
  Future<void> tarar() async {
    var ligou = false;
    await _enviarEAguardar(
      _tare,
      (estado) {
        if (estado.taraEmAndamento) {
          ligou = true;
          return false;
        }
        return ligou;
      },
      tempoLimiteTara,
      'O equipamento não concluiu a tara.',
    );
  }

  /// Encerra os fluxos sem tratar o fim como erro e sem fechar a conexão, que
  /// é de quem a abriu.
  Future<void> encerrar() async {
    _adquirindo = false;
    await _assinaturaMedicoes.cancel();
    await _assinaturaEstados.cancel();
    await _amostras.close();
    await _estados.close();
  }

  Future<void> _enviar(List<int> comando) =>
      _conexao.escreverControle(Uint8List.fromList(comando));

  Future<void> _enviarEAguardar(
    List<int> comando,
    bool Function(EstadoEquipamento estado) concluido,
    Duration tempoLimite,
    String mensagem,
  ) async {
    final conclusao = Completer<void>();
    final assinatura = _estados.stream.listen((estado) {
      if (!conclusao.isCompleted && concluido(estado)) conclusao.complete();
    });
    try {
      await _enviar(comando);
      await conclusao.future.timeout(
        tempoLimite,
        onTimeout: () => throw TimeoutException(mensagem, tempoLimite),
      );
    } finally {
      await assinatura.cancel();
    }
  }

  void _receberPacote(Uint8List pacote) {
    _aoProgredir?.call();
    if (_descartandoPacotes) {
      _pacotesDescartadosAoIniciar++;
      return;
    }
    final List<AmostraForca> amostras;
    try {
      amostras = PacoteMedicao.decodificar(pacote);
    } on FormatException {
      _pacotesInvalidos++;
      return;
    }
    amostras.forEach(_amostras.add);
  }

  void _receberEstado(Uint8List dados) {
    final EstadoEquipamento estado;
    try {
      estado = EstadoEquipamento.decodificar(dados);
    } on FormatException {
      return;
    }
    _aoProgredir?.call();
    _ultimoEstado = estado;
    _estados.add(estado);
    if (_adquirindo && !estado.aquisicaoEmAndamento) {
      _adquirindo = false;
      _paradaDoEquipamento = _encerrarParadaDoEquipamento();
    }
  }

  /// Com o bit desligado, a fila já foi entregue; depois da espera por pacotes
  /// atrasados, encerra o fluxo de amostras com erro.
  Future<void> _encerrarParadaDoEquipamento() async {
    await Future<void>.delayed(esperaPacotesAtrasados);
    _paradaDoEquipamento = null;
    if (!_amostras.isClosed) {
      _amostras.addError(StateError('O equipamento parou a medição sozinho.'));
    }
  }
}
