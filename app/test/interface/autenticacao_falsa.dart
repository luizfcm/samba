import 'dart:async';

import 'package:samba_app/nucleo/autenticacao/servico_autenticacao.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

User conta({Map<String, dynamic> metadados = const {}}) => User(
  id: 'conta-teste',
  appMetadata: const {},
  userMetadata: metadados,
  aud: 'authenticated',
  email: 'ana@exemplo.com',
  createdAt: '2026-01-01',
);

/// Conta em memória: atualizar o perfil mescla os metadados, como o Auth.
class AutenticacaoFalsa implements ServicoAutenticacao {
  AutenticacaoFalsa({this.usuarioAtual});

  @override
  User? usuarioAtual;

  Object? erroAoAtualizar;
  Completer<void>? atualizacaoPendente;
  final perfisSalvos = <Map<String, Object>>[];
  int logouts = 0;

  @override
  Stream<AuthState> get mudancas => const Stream.empty();

  @override
  Future<void> entrar({required String email, required String senha}) async {}

  @override
  Future<bool> cadastrar({
    required String email,
    required String senha,
    required Map<String, dynamic> dadosAtleta,
  }) async => false;

  @override
  Future<void> sair() async {
    logouts++;
  }

  @override
  Future<void> atualizarPerfil({
    required String nome,
    required double alturaCm,
    required double pesoKg,
  }) async {
    final dados = {'nome': nome, 'altura_cm': alturaCm, 'peso_kg': pesoKg};
    perfisSalvos.add(dados);
    await atualizacaoPendente?.future;
    if (erroAoAtualizar case final erro?) throw erro;
    usuarioAtual = conta(metadados: {...?usuarioAtual?.userMetadata, ...dados});
  }

  Object? erroAoEnviarRecuperacao;
  Completer<void>? envioPendente;
  final recuperacoesEnviadas = <String>[];

  @override
  Future<void> enviarRecuperacaoSenha(String email) async {
    recuperacoesEnviadas.add(email);
    await envioPendente?.future;
    if (erroAoEnviarRecuperacao case final erro?) throw erro;
  }

  Object? erroAoRedefinir;
  final senhasRedefinidas = <String>[];

  @override
  Future<void> redefinirSenha(String novaSenha) async {
    senhasRedefinidas.add(novaSenha);
    if (erroAoRedefinir case final erro?) throw erro;
  }
}
