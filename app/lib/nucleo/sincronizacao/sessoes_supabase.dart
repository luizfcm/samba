import 'dart:async';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'servico_sincronizacao.dart';

class SessoesSupabase implements SessoesRemotas {
  SessoesSupabase({
    required String url,
    required String chave,
    required GoTrueClient auth,
    required String usuario,
    required void Function() conferir,
    http.Client? transporte,
  }) : _usuario = usuario {
    _observarConta = auth.onAuthStateChange.listen((evento) {
      final conta = evento.session?.user.id;
      if (evento.event == AuthChangeEvent.signedOut ||
          (conta != null && conta != usuario)) {
        _revogado = true;
      }
    }, onError: (Object _) {});
    _conferir = () {
      conferir();
      final sessao = auth.currentSession;
      if (_revogado ||
          sessao == null ||
          sessao.user.id != usuario ||
          sessao.user.isAnonymous) {
        throw StateError('A conta mudou durante a sincronização.');
      }
      return sessao.accessToken;
    };
    // Cliente restrito a esta operação. Nunca usa o token de outra conta.
    _cliente = SupabaseClient(
      url,
      chave,
      accessToken: () async => _conferir(),
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      storageOptions: const StorageClientOptions(retryAttempts: 0),
      httpClient: transporte,
    );
  }

  static const _prazo = Duration(seconds: 45);
  final String _usuario;
  late final SupabaseClient _cliente;
  late final StreamSubscription<AuthState> _observarConta;
  late final String Function() _conferir;
  bool _revogado = false;

  PostgrestQueryBuilder get _sessoes => _cliente.from('sessoes_sincronizadas');
  StorageFileApi get _arquivos => _cliente.storage.from('samba-amostras');

  @override
  void conferirConta() => _conferir();

  @override
  Future<Map<String, Object?>> registrar(Map<String, Object?> manifesto) async {
    _conferir();
    await _sessoes
        .upsert(manifesto, onConflict: 'usuario_id,id', ignoreDuplicates: true)
        .timeout(_prazo);
    _conferir();
    return _sessoes
        .select()
        .eq('usuario_id', _usuario)
        .eq('id', manifesto['id'] as String)
        .single()
        .timeout(_prazo);
  }

  @override
  Future<void> enviar(String caminho, Uint8List bytes) async {
    _conferir();
    try {
      await _arquivos
          .uploadBinary(
            caminho,
            bytes,
            fileOptions: const FileOptions(
              contentType: 'application/gzip',
              upsert: false,
            ),
          )
          .timeout(_prazo);
    } on StorageException catch (erro) {
      final tipo = erro.error?.toLowerCase();
      if (erro.statusCode != '409' &&
          tipo != 'duplicate' &&
          tipo != 'resourcealreadyexists') {
        rethrow;
      }
      // A confirmação do backend ainda precisa validar o objeto já existente.
    }
  }

  @override
  Future<void> confirmar(String id) async {
    _conferir();
    final resposta = await _cliente.functions
        .invoke('confirmar-sessao', body: {'id': id})
        .timeout(_prazo);
    _conferir();
    final corpo = resposta.data;
    if (resposta.status != 200 ||
        corpo is! Map ||
        corpo['estado'] != 'completa' ||
        corpo['id'] != id) {
      throw StateError('Confirmação remota inválida.');
    }
  }

  @override
  Stream<Map<String, Object?>> listarCompletas() async* {
    const limite = 100;
    String? depois;
    while (true) {
      _conferir();
      var consulta = _sessoes
          .select()
          .eq('usuario_id', _usuario)
          .eq('estado', 'completa');
      if (depois != null) consulta = consulta.gt('id', depois);
      final pagina = await consulta
          .order('id', ascending: true)
          .limit(limite)
          .timeout(_prazo);
      for (final sessao in pagina) {
        _conferir();
        yield sessao;
      }
      if (pagina.length < limite) return;
      depois = pagina.last['id'] as String;
    }
  }

  @override
  Future<Uint8List> baixar(String caminho) {
    _conferir();
    return _arquivos.download(caminho).timeout(_prazo);
  }

  @override
  Future<void> fechar() async {
    _revogado = true;
    await _observarConta.cancel();
    await _cliente.dispose();
  }
}
