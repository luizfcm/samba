import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:samba_app/interface/views/nova_senha_view.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../autenticacao_falsa.dart';

Future<List<int>> abrir(WidgetTester tester, AutenticacaoFalsa auth) async {
  tester.view.physicalSize = const Size(800, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final conclusoes = <int>[];
  await tester.pumpWidget(
    MaterialApp(
      home: NovaSenhaView(
        autenticacao: auth,
        aoConcluir: () => conclusoes.add(1),
      ),
    ),
  );
  return conclusoes;
}

Future<void> salvar(
  WidgetTester tester,
  String senha, [
  String? confirmacao,
]) async {
  await tester.enterText(find.byType(TextField).at(0), senha);
  await tester.enterText(find.byType(TextField).at(1), confirmacao ?? senha);
  await tester.tap(find.text('Salvar senha'));
  await tester.pumpAndSettle();
}

void main() {
  group('NovaSenhaView', () {
    testWidgets('salva a senha, confirma e segue ao continuar', (tester) async {
      final auth = AutenticacaoFalsa(usuarioAtual: conta());
      final conclusoes = await abrir(tester, auth);

      await salvar(tester, 'senha-nova');

      expect(auth.senhasRedefinidas, ['senha-nova']);
      expect(find.text('Senha alterada'), findsOneWidget);
      expect(conclusoes, isEmpty);

      await tester.tap(find.text('Continuar'));
      expect(conclusoes, [1]);
    });

    testWidgets('sair desiste da recuperação pela conta', (tester) async {
      final auth = AutenticacaoFalsa(usuarioAtual: conta());
      final conclusoes = await abrir(tester, auth);

      await tester.tap(find.text('Sair'));
      await tester.pumpAndSettle();

      expect(auth.logouts, 1);
      expect(auth.senhasRedefinidas, isEmpty);
      expect(conclusoes, isEmpty);
    });

    for (final (senha, confirmacao, mensagem) in [
      ('', '', 'Preencha os dois campos'),
      ('12345', '12345', 'A senha deve ter pelo menos 6 caracteres'),
      ('senha-nova', 'senha-outra', 'As senhas não são iguais'),
    ]) {
      testWidgets('não salva e mostra "$mensagem"', (tester) async {
        final auth = AutenticacaoFalsa(usuarioAtual: conta());
        await abrir(tester, auth);

        await salvar(tester, senha, confirmacao);

        expect(find.text(mensagem), findsOneWidget);
        expect(auth.senhasRedefinidas, isEmpty);
      });
    }

    for (final (erro, mensagem) in [
      (
        AuthException(
          'New password should be different',
          code: 'same_password',
        ),
        'A nova senha precisa ser diferente da anterior.',
      ),
      (
        AuthException('Internal error', statusCode: '500'),
        'Não foi possível salvar a nova senha. Tente novamente.',
      ),
      (
        Exception('sem rede'),
        'Não foi possível salvar a nova senha. Verifique a conexão.',
      ),
    ]) {
      testWidgets('com erro ao salvar, fica na tela: "$mensagem"', (
        tester,
      ) async {
        final auth = AutenticacaoFalsa(usuarioAtual: conta())
          ..erroAoRedefinir = erro;
        final conclusoes = await abrir(tester, auth);

        await salvar(tester, 'senha-nova');

        expect(find.text(mensagem), findsOneWidget);
        expect(find.text('Senha alterada'), findsNothing);
        expect(find.text('Salvar senha'), findsOneWidget);
        expect(conclusoes, isEmpty);
      });
    }
  });
}
