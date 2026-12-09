import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:samba_app/funcionalidades/medicao/aplicacao/gerenciador_equipamento.dart';
import 'package:samba_app/interface/views/historico_view.dart';
import 'package:samba_app/interface/views/home_view.dart';
import 'package:samba_app/interface/views/login_view.dart';
import 'package:samba_app/interface/views/nova_senha_view.dart';
import 'package:samba_app/main.dart';
import 'package:samba_app/nucleo/autenticacao/servico_autenticacao.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'equipamento_falso.dart';

const _conta = User(
  id: 'conta-teste',
  appMetadata: {},
  userMetadata: {'nome': 'Ana'},
  aud: 'authenticated',
  email: 'ana@example.test',
  createdAt: '2026-01-01',
);

class _AuthFalsa implements ServicoAutenticacao {
  final eventos = StreamController<AuthState>.broadcast();
  AuthException? erroLogin;
  Map<String, dynamic>? dadosCadastro;
  bool confirmarEmail = true;
  int logouts = 0;

  @override
  User? usuarioAtual;

  @override
  Stream<AuthState> get mudancas => eventos.stream;

  @override
  Future<void> entrar({required String email, required String senha}) async {
    if (erroLogin case final erro?) throw erro;
    expect(email, _conta.email);
    expect(senha, 'senha-teste');
    usuarioAtual = _conta;
    eventos.add(const AuthState(AuthChangeEvent.signedIn, null));
  }

  @override
  Future<bool> cadastrar({
    required String email,
    required String senha,
    required Map<String, dynamic> dadosAtleta,
  }) async {
    expect(email, _conta.email);
    expect(senha, 'senha-teste');
    dadosCadastro = dadosAtleta;
    if (confirmarEmail) return false;
    await entrar(email: email, senha: senha);
    return true;
  }

  @override
  Future<void> sair() async {
    logouts++;
    usuarioAtual = null;
    eventos.add(const AuthState(AuthChangeEvent.signedOut, null));
  }

  @override
  Future<void> atualizarPerfil({
    required String nome,
    required double alturaCm,
    required double pesoKg,
  }) async {}

  @override
  Future<void> enviarRecuperacaoSenha(String email) async {}

  final senhasRedefinidas = <String>[];

  @override
  Future<void> redefinirSenha(String novaSenha) async {
    senhasRedefinidas.add(novaSenha);
    eventos.add(const AuthState(AuthChangeEvent.userUpdated, null));
  }

  /// Como o link do e-mail: a sessão da conta recuperada e o evento.
  void abrirLinkDeRecuperacao(User conta) {
    usuarioAtual = conta;
    eventos.add(const AuthState(AuthChangeEvent.passwordRecovery, null));
  }
}

Future<void> _abrirApp(WidgetTester tester, _AuthFalsa auth) async {
  await tester.binding.setSurfaceSize(const Size(430, 900));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final gerenciador = GerenciadorEquipamento(conector: ConectorFalso());
  addTearDown(gerenciador.dispose);
  addTearDown(auth.eventos.close);
  await tester.pumpWidget(
    AplicativoSamba(gerenciador: gerenciador, autenticacao: auth),
  );
  expect(find.byType(CircularProgressIndicator), findsOneWidget);
  await tester.pump(const Duration(seconds: 2));
  await tester.pumpAndSettle();
}

Future<void> _preencher(WidgetTester tester, String campo, String texto) async {
  await tester.enterText(find.widgetWithText(TextField, campo), texto);
}

Future<void> _tocar(WidgetTester tester, String texto) async {
  final alvo = find.text(texto);
  await tester.ensureVisible(alvo);
  await tester.pumpAndSettle();
  await tester.tap(alvo);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('splash restaura a conta e logout descarta as rotas internas', (
    tester,
  ) async {
    final auth = _AuthFalsa()..usuarioAtual = _conta;
    await _abrirApp(tester, auth);
    await tester.tap(find.byTooltip('Perfil'));
    await tester.pumpAndSettle();
    expect(find.text(_conta.email!), findsOneWidget);
    await _tocar(tester, 'Sair da Conta');
    expect(auth.logouts, 1);
    final login = find.byType(LoginView);
    expect(login, findsOneWidget);
    final navigator = Navigator.of(tester.element(login));
    expect(navigator.canPop(), isFalse);
    unawaited(navigator.pushNamed('/historico'));
    await tester.pumpAndSettle();
    expect(find.byType(HistoricoView), findsNothing);
    expect(login, findsOneWidget);
  });

  testWidgets('login trata e-mail não confirmado e só abre Home com sessão', (
    tester,
  ) async {
    final auth = _AuthFalsa()
      ..erroLogin = const AuthException(
        'Email not confirmed',
        code: 'email_not_confirmed',
      );
    await _abrirApp(tester, auth);
    await _preencher(tester, 'E-mail', _conta.email!);
    await _preencher(tester, 'Senha', 'senha-teste');
    await _tocar(tester, 'Entrar');
    expect(find.text('Confirme seu e-mail antes de entrar.'), findsOneWidget);
    expect(find.byType(HomeView), findsNothing);

    auth.erroLogin = null;
    await _tocar(tester, 'Entrar');
    expect(find.byType(HomeView), findsOneWidget);
  });

  group('link de recuperação', () {
    const outraConta = User(
      id: 'conta-outra',
      appMetadata: {},
      userMetadata: {'nome': 'Bia'},
      aud: 'authenticated',
      email: 'bia@example.test',
      createdAt: '2026-01-01',
    );

    Future<void> salvarNovaSenha(WidgetTester tester) async {
      await _preencher(tester, 'Nova senha', 'senha-nova');
      await _preencher(tester, 'Confirmar nova senha', 'senha-nova');
      await _tocar(tester, 'Salvar senha');
      await _tocar(tester, 'Continuar');
    }

    testWidgets('abre a nova senha antes da Home a partir do login', (
      tester,
    ) async {
      final auth = _AuthFalsa();
      await _abrirApp(tester, auth);
      expect(find.byType(LoginView), findsOneWidget);

      auth.abrirLinkDeRecuperacao(_conta);
      await tester.pumpAndSettle();

      expect(find.byType(NovaSenhaView), findsOneWidget);
      expect(find.byType(HomeView), findsNothing);

      await salvarNovaSenha(tester);

      expect(auth.senhasRedefinidas, ['senha-nova']);
      expect(find.byType(NovaSenhaView), findsNothing);
      expect(find.byType(HomeView), findsOneWidget);
    });

    for (final conta in [_conta, outraConta]) {
      testWidgets('com o app aberto, troca as rotas para a nova senha '
          '(${conta.id})', (tester) async {
        final auth = _AuthFalsa()..usuarioAtual = _conta;
        await _abrirApp(tester, auth);
        await tester.tap(find.byTooltip('Perfil'));
        await tester.pumpAndSettle();

        auth.abrirLinkDeRecuperacao(conta);
        await tester.pumpAndSettle();

        final novaSenha = find.byType(NovaSenhaView);
        expect(novaSenha, findsOneWidget);
        expect(Navigator.of(tester.element(novaSenha)).canPop(), isFalse);

        await salvarNovaSenha(tester);

        expect(find.byType(HomeView), findsOneWidget);
        expect(auth.usuarioAtual!.id, conta.id);
      });
    }

    testWidgets('sair da nova senha volta ao login e limpa a recuperação', (
      tester,
    ) async {
      final auth = _AuthFalsa();
      await _abrirApp(tester, auth);
      auth.abrirLinkDeRecuperacao(_conta);
      await tester.pumpAndSettle();

      await _tocar(tester, 'Sair');

      expect(auth.logouts, 1);
      expect(find.byType(LoginView), findsOneWidget);
      expect(find.byType(NovaSenhaView), findsNothing);

      // Entrar de novo vai para a Home, não para a nova senha.
      await _preencher(tester, 'E-mail', _conta.email!);
      await _preencher(tester, 'Senha', 'senha-teste');
      await _tocar(tester, 'Entrar');
      expect(find.byType(HomeView), findsOneWidget);
      expect(find.byType(NovaSenhaView), findsNothing);
    });

    testWidgets('as outras rotas mostram a nova senha até ela ser salva', (
      tester,
    ) async {
      final auth = _AuthFalsa();
      await _abrirApp(tester, auth);
      auth.abrirLinkDeRecuperacao(_conta);
      await tester.pumpAndSettle();

      final navigator = Navigator.of(
        tester.element(find.byType(NovaSenhaView)),
      );
      unawaited(navigator.pushNamed('/historico'));
      await tester.pumpAndSettle();

      expect(find.byType(HistoricoView), findsNothing);
      expect(find.byType(NovaSenhaView), findsOneWidget);
    });
  });

  for (final confirmarEmail in [true, false]) {
    testWidgets('cadastro em dois passos com confirmação=$confirmarEmail', (
      tester,
    ) async {
      final auth = _AuthFalsa()..confirmarEmail = confirmarEmail;
      await _abrirApp(tester, auth);
      await _tocar(tester, 'Criar conta');
      await _preencher(tester, 'Nome', 'Ana');
      await _preencher(tester, 'E-mail', _conta.email!);
      await _preencher(tester, 'Senha', 'senha-teste');
      await _preencher(tester, 'Confirmar senha', 'senha-teste');
      await _tocar(tester, 'Continuar');
      await _preencher(tester, 'Peso (kg) — ex: 72,5', '70,5');
      await _preencher(tester, 'Altura (cm) — ex: 175', '175');
      await _tocar(tester, 'Concluir Cadastro');

      expect(auth.dadosCadastro, {
        'nome': 'Ana',
        'peso_kg': 70.5,
        'altura_cm': 175,
      });
      if (confirmarEmail) {
        expect(find.byType(LoginView), findsOneWidget);
        expect(find.textContaining('Verifique seu e-mail'), findsOneWidget);
      } else {
        expect(find.byType(HomeView), findsOneWidget);
      }
    });
  }
}
