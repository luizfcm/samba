import 'dart:async';

import 'package:flutter/foundation.dart';

enum EstadoConexaoUI { desconectado, procurando, conectado }

int nivelBateria(int percentual) => (percentual / 25).ceil().clamp(0, 4);

class ConexaoEquipamentoSimulada extends ChangeNotifier {
  ConexaoEquipamentoSimulada({
    this.duracaoBusca = const Duration(seconds: 2),
    this.bateriaSimuladaPercentual = 80,
  });

  static final ConexaoEquipamentoSimulada instancia =
      ConexaoEquipamentoSimulada();

  final Duration duracaoBusca;
  final int bateriaSimuladaPercentual;

  EstadoConexaoUI _estado = EstadoConexaoUI.desconectado;
  String? _nomeDispositivo;
  int? _bateriaPercentual;
  Timer? _timer;
  bool _encerrado = false;

  EstadoConexaoUI get estado => _estado;
  bool get conectado => _estado == EstadoConexaoUI.conectado;
  String? get nomeDispositivo => _nomeDispositivo;
  int? get bateriaPercentual => _bateriaPercentual;

  /// De 0 a 4, em passos de 1/4. Nulo quando a bateria não é conhecida.
  int? get bateriaNivel {
    final percentual = _bateriaPercentual;
    return percentual == null ? null : nivelBateria(percentual);
  }

  void conectar() {
    if (_estado != EstadoConexaoUI.desconectado) return;
    _alterar(EstadoConexaoUI.procurando);
    _timer = Timer(duracaoBusca, () {
      _nomeDispositivo = 'SAMBA-A1B2';
      _bateriaPercentual = bateriaSimuladaPercentual;
      _alterar(EstadoConexaoUI.conectado);
    });
  }

  void desconectar() {
    _timer?.cancel();
    _timer = null;
    _nomeDispositivo = null;
    _bateriaPercentual = null;
    _alterar(EstadoConexaoUI.desconectado);
  }

  @override
  void dispose() {
    _encerrado = true;
    _timer?.cancel();
    super.dispose();
  }

  void _alterar(EstadoConexaoUI estado) {
    _estado = estado;
    if (!_encerrado) notifyListeners();
  }
}
