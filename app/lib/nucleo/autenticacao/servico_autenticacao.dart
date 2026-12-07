import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

abstract interface class ServicoAutenticacao {
  User? get usuarioAtual;
  Stream<AuthState> get mudancas;

  Future<void> entrar({required String email, required String senha});
  Future<bool> cadastrar({
    required String email,
    required String senha,
    required Map<String, dynamic> dadosAtleta,
  });
  Future<void> sair();
}

class AutenticacaoSupabase implements ServicoAutenticacao {
  AutenticacaoSupabase(this._auth);

  final GoTrueClient _auth;

  @override
  User? get usuarioAtual {
    final usuario = _auth.currentSession?.user;
    return usuario?.isAnonymous == false ? usuario : null;
  }

  @override
  Stream<AuthState> get mudancas => _auth.onAuthStateChange;

  @override
  Future<void> entrar({required String email, required String senha}) async {
    await _auth.signInWithPassword(email: email, password: senha);
  }

  /// Retorna true quando o cadastro já iniciou uma sessão.
  @override
  Future<bool> cadastrar({
    required String email,
    required String senha,
    required Map<String, dynamic> dadosAtleta,
  }) async {
    final usaLinkDoApp =
        !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);
    final resposta = await _auth.signUp(
      email: email,
      password: senha,
      data: dadosAtleta,
      emailRedirectTo: usaLinkDoApp ? 'samba-auth://confirmacao' : null,
    );
    return resposta.session != null;
  }

  @override
  Future<void> sair() => _auth.signOut();
}
