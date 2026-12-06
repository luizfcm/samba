import 'dart:isolate';
import 'dart:typed_data';

import '../modelos/destaque_sessao.dart';
import '../persistencia/banco_local.dart';
import 'amostras_compactadas.dart';

enum EstadoSincronizacao { sincronizando, sincronizado, falha }

abstract interface class SessoesRemotas {
  void conferirConta();
  Future<Map<String, Object?>> registrar(Map<String, Object?> manifesto);
  Future<void> enviar(String caminho, Uint8List bytes);
  Future<void> confirmar(String id);
  Stream<Map<String, Object?>> listarCompletas();
  Future<Uint8List> baixar(String caminho);
  Future<void> fechar();
}

typedef ResultadoSincronizacao = ({int enviados, int recuperados, int falhas});

class ServicoSincronizacao {
  ServicoSincronizacao(this._banco, this._abrirRemoto);

  final BancoLocal _banco;
  final SessoesRemotas Function(String usuario, void Function() conferir)
  _abrirRemoto;
  bool _ocupado = false;

  Future<ResultadoSincronizacao> sincronizar({
    bool recuperar = true,
    void Function(String id, EstadoSincronizacao estado)? aoMudar,
  }) async {
    final usuario = _banco.exigirUsuario();
    if (_ocupado) throw StateError('Já há uma sincronização em andamento.');
    _ocupado = true;
    SessoesRemotas? remoto;
    var enviados = 0;
    var recuperados = 0;
    var falhas = 0;
    void verificarLocal() => _banco.exigirUsuario(esperado: usuario);
    void conferir() {
      verificarLocal();
      remoto?.conferirConta();
    }

    try {
      final api = remoto = _abrirRemoto(usuario, verificarLocal);
      final pendentes = await _banco.listarPendentes(usuario);
      for (final sessao in pendentes) {
        conferir();
        final id = sessao['id'] as String;
        aoMudar?.call(id, EstadoSincronizacao.sincronizando);
        try {
          await _enviar(api, sessao, usuario, conferir);
          conferir();
          enviados++;
          aoMudar?.call(id, EstadoSincronizacao.sincronizado);
        } catch (_) {
          conferir();
          falhas++;
          aoMudar?.call(id, EstadoSincronizacao.falha);
        }
      }
      if (recuperar) {
        try {
          conferir();
          await for (final sessao in api.listarCompletas()) {
            conferir();
            try {
              if (await _recuperar(api, sessao, usuario, conferir)) {
                recuperados++;
              }
            } catch (_) {
              conferir();
              falhas++;
            }
          }
        } catch (_) {
          conferir();
          falhas++;
        }
      }
      conferir();
      return (enviados: enviados, recuperados: recuperados, falhas: falhas);
    } finally {
      try {
        await remoto?.fechar();
      } finally {
        _ocupado = false;
      }
    }
  }

  Future<void> _enviar(
    SessoesRemotas remoto,
    Map<String, Object?> sessao,
    String usuario,
    void Function() conferir,
  ) async {
    final id = _idDaConta(sessao, usuario);
    final linhas = await _banco.listarAmostrasDaSessao(id);
    conferir();
    final arquivo = await Isolate.run(() => AmostrasCompactadas.criar(linhas));
    conferir();
    if (arquivo.total != sessao['total_amostras']) {
      throw const FormatException('Contagem local divergente.');
    }
    final manifesto = {
      for (final campo in [
        'id',
        'usuario_id',
        'exercicio',
        'inicio_utc',
        'frequencia_hz',
        'total_amostras',
        'pico_forca_n',
        'melhor_altura_m',
        'versao_metricas',
      ])
        campo: sessao[campo],
      'versao_arquivo': 1,
      'sha256': arquivo.hash,
      'tamanho_bytes': arquivo.bytes.length,
    };
    final registrada = await remoto.registrar(manifesto);
    conferir();
    _idDaConta(registrada, usuario);
    if (registrada['id'] != id ||
        registrada['versao_arquivo'] != 1 ||
        registrada['sha256'] != arquivo.hash ||
        registrada['tamanho_bytes'] != arquivo.bytes.length ||
        registrada['total_amostras'] != arquivo.total ||
        registrada['exercicio'] != manifesto['exercicio'] ||
        registrada['frequencia_hz'] != manifesto['frequencia_hz'] ||
        _data(registrada) != _data(manifesto)) {
      throw const FormatException('Manifesto remoto divergente.');
    }
    if (registrada['estado'] == 'pendente') {
      await remoto.enviar(_caminho(usuario, id), arquivo.bytes);
      conferir();
      await remoto.confirmar(id);
    } else if (registrada['estado'] != 'completa') {
      throw const FormatException('Estado remoto desconhecido.');
    }
    conferir();
    await _banco.confirmarSincronizacao(id, usuario);
  }

  Future<bool> _recuperar(
    SessoesRemotas remoto,
    Map<String, Object?> sessao,
    String usuario,
    void Function() conferir,
  ) async {
    final id = _idDaConta(sessao, usuario);
    if (sessao['estado'] != 'completa' || sessao['versao_arquivo'] != 1) {
      throw const FormatException('Sessão remota indisponível.');
    }
    if (await _banco.buscarSessao(id) != null) return false;
    conferir();
    final manifesto = (
      hash: sessao['sha256'] as String,
      tamanho: sessao['tamanho_bytes'] as int,
      total: sessao['total_amostras'] as int,
    );
    if (manifesto.tamanho <= 0 ||
        manifesto.tamanho > AmostrasCompactadas.limiteGzip) {
      throw const FormatException('Tamanho remoto inválido.');
    }
    final bytes = await remoto.baixar(_caminho(usuario, id));
    conferir();
    final amostras = await Isolate.run(
      () => AmostrasCompactadas.recuperar(
        bytes,
        hash: manifesto.hash,
        tamanho: manifesto.tamanho,
        total: manifesto.total,
      ),
    );
    conferir();
    return _banco.restaurarSessao(
      id: id,
      usuario: usuario,
      exercicio: sessao['exercicio'] as String,
      inicioUtc: _data(sessao),
      frequenciaHz: sessao['frequencia_hz'] as int,
      amostras: amostras,
      destaque: DestaqueSessao.deLinha(sessao),
    );
  }

  static DateTime _data(Map<String, Object?> sessao) =>
      DateTime.parse(sessao['inicio_utc'] as String).toUtc();

  static String _idDaConta(Map<String, Object?> sessao, String usuario) {
    final id = sessao['id'];
    if (sessao['usuario_id'] != usuario ||
        id is! String ||
        !RegExp(r'^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$').hasMatch(id)) {
      throw const FormatException('Identidade da sessão inválida.');
    }
    return id;
  }

  static String _caminho(String usuario, String id) =>
      '$usuario/$id/amostras-v1.csv.gz';
}
