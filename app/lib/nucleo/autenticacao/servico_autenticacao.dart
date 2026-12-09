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

  /// Grava nome, altura e peso nos metadados da conta, com as mesmas chaves do
  /// cadastro; os demais metadados são mantidos.
  Future<void> atualizarPerfil({
    required String nome,
    required double alturaCm,
    required double pesoKg,
  });

  /// Pede o e-mail com o link de recuperação; o link abre o app e chega como
  /// [AuthChangeEvent.passwordRecovery] em [mudancas].
  Future<void> enviarRecuperacaoSenha(String email);

  /// Troca a senha da conta atual.
  Future<void> redefinirSenha(String novaSenha);
}

/// No Android e no iOS, os links do e-mail voltam para o app.
bool get _usaLinkDoApp =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS);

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
    final resposta = await _auth.signUp(
      email: email,
      password: senha,
      data: dadosAtleta,
      emailRedirectTo: _usaLinkDoApp ? 'samba-auth://confirmacao' : null,
    );
    return resposta.session != null;
  }

  @override
  Future<void> sair() => _auth.signOut();

  @override
  Future<void> atualizarPerfil({
    required String nome,
    required double alturaCm,
    required double pesoKg,
  }) async {
    // O Auth mescla `data` nos metadados atuais: chaves ausentes continuam.
    await _auth.updateUser(
      UserAttributes(
        data: {'nome': nome, 'altura_cm': alturaCm, 'peso_kg': pesoKg},
      ),
    );
  }

  @override
  Future<void> enviarRecuperacaoSenha(String email) =>
      _auth.resetPasswordForEmail(
        email,
        redirectTo: _usaLinkDoApp ? 'samba-auth://recuperacao' : null,
      );

  @override
  Future<void> redefinirSenha(String novaSenha) async {
    await _auth.updateUser(UserAttributes(password: novaSenha));
  }
}
