import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:samba_app/interface/views/esquecisenha_view.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../autenticacao_falsa.dart';

Future<void> abrir(WidgetTester tester, AutenticacaoFalsa auth) async {
  tester.view.physicalSize = const Size(800, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(home: EsqueciSenhaView(autenticacao: auth)),
  );
}

Future<void> enviar(WidgetTester tester, String email) async {
  await tester.enterText(find.byType(TextField), email);
  await tester.tap(find.text('Enviar link'));
  await tester.pumpAndSettle();
}

void main() {
  group('EsqueciSenhaView', () {
    testWidgets('envia o link e mostra a confirmação neutra', (tester) async {
      final auth = AutenticacaoFalsa();
      await abrir(tester, auth);

      await enviar(tester, '  ana@exemplo.com ');

      expect(auth.recuperacoesEnviadas, ['ana@exemplo.com']);
      expect(find.text('Verifique seu e-mail'), findsOneWidget);
      expect(
        find.textContaining('Se existir uma conta para ana@exemplo.com'),
        findsOneWidget,
      );
    });

    testWidgets('mostra "Enviando..." enquanto pede o link', (tester) async {
      final auth = AutenticacaoFalsa()..envioPendente = Completer<void>();
      await abrir(tester, auth);

      await tester.enterText(find.byType(TextField), 'ana@exemplo.com');
      await tester.tap(find.text('Enviar link'));
      await tester.pump();
      expect(find.text('Enviando...'), findsOneWidget);

      auth.envioPendente!.complete();
      await tester.pumpAndSettle();
      expect(find.text('Verifique seu e-mail'), findsOneWidget);
    });

    testWidgets('não envia com e-mail inválido', (tester) async {
      final auth = AutenticacaoFalsa();
      await abrir(tester, auth);

      await enviar(tester, 'sem-arroba');

      expect(find.text('Informe um e-mail válido'), findsOneWidget);
      expect(auth.recuperacoesEnviadas, isEmpty);
    });

    for (final (descricao, erro, mensagem) in [
      (
        'o limite de envio pelo status',
        AuthException('Too many requests', statusCode: '429'),
        'Muitos pedidos. Tente de novo mais tarde.',
      ),
      (
        'o limite de envio pela mensagem',
        AuthException('Email rate limit exceeded', statusCode: '400'),
        'Muitos pedidos. Tente de novo mais tarde.',
      ),
      (
        'o e-mail não autorizado pelo serviço padrão',
        AuthException('Email address not authorized', statusCode: '400'),
        'Não foi possível enviar o e-mail para este endereço.',
      ),
      (
        'outro erro do serviço',
        AuthException('Internal error', statusCode: '500'),
        'Não foi possível enviar agora. Verifique a conexão.',
      ),
      (
        'a falta de conexão',
        Exception('sem rede'),
        'Não foi possível enviar agora. Verifique a conexão.',
      ),
    ]) {
      testWidgets('mostra $descricao', (tester) async {
        final auth = AutenticacaoFalsa()..erroAoEnviarRecuperacao = erro;
        await abrir(tester, auth);

        await enviar(tester, 'ana@exemplo.com');

        expect(find.text(mensagem), findsOneWidget);
        expect(find.text('Verifique seu e-mail'), findsNothing);
        expect(find.text('Enviar link'), findsOneWidget);
      });
    }
  });
}
