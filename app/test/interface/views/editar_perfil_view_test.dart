import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:samba_app/interface/views/editar_perfil_view.dart';

import '../autenticacao_falsa.dart';

AutenticacaoFalsa contaDaAna() => AutenticacaoFalsa(
  usuarioAtual: conta(
    metadados: {
      'nome': 'Ana',
      'altura_cm': 175,
      'peso_kg': 70.5,
      'nascimento': '2000-01-01',
    },
  ),
);

/// Abre a edição por cima de uma tela, como no app, e guarda o que ela devolve
/// ao fechar.
Future<List<bool?>> abrir(WidgetTester tester, AutenticacaoFalsa auth) async {
  // A tela rola, mas os botões precisam estar visíveis para o toque.
  tester.view.physicalSize = const Size(800, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final resultados = <bool?>[];
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (contexto) => TextButton(
          onPressed: () async {
            resultados.add(
              await Navigator.push<bool>(
                contexto,
                MaterialPageRoute(
                  builder: (_) => EditarPerfilView(autenticacao: auth),
                ),
              ),
            );
          },
          child: const Text('abrir'),
        ),
      ),
    ),
  );
  await tester.tap(find.text('abrir'));
  await tester.pumpAndSettle();
  return resultados;
}

Finder campo(int posicao) => find.byType(TextField).at(posicao);

String textoDoCampo(WidgetTester tester, int posicao) =>
    tester.widget<TextField>(campo(posicao)).controller!.text;

Future<void> preencher(
  WidgetTester tester, {
  String? nome,
  String? altura,
  String? peso,
}) async {
  if (nome != null) await tester.enterText(campo(0), nome);
  if (altura != null) await tester.enterText(campo(1), altura);
  if (peso != null) await tester.enterText(campo(2), peso);
}

void main() {
  group('EditarPerfilView', () {
    testWidgets('mostra os dados da conta e o e-mail só para leitura', (
      tester,
    ) async {
      await abrir(tester, contaDaAna());

      expect(find.byType(TextField), findsNWidgets(3));
      expect(textoDoCampo(tester, 0), 'Ana');
      expect(textoDoCampo(tester, 1), '175');
      expect(textoDoCampo(tester, 2), '70,5');
      expect(find.text('ana@exemplo.com'), findsOneWidget);
    });

    testWidgets('salva na conta e volta', (tester) async {
      final auth = contaDaAna();
      final resultados = await abrir(tester, auth);

      await preencher(
        tester,
        nome: '  Bruno Lima ',
        altura: '181',
        peso: '82,4',
      );
      await tester.tap(find.text('Salvar alterações'));
      await tester.pumpAndSettle();

      expect(auth.perfisSalvos, [
        {'nome': 'Bruno Lima', 'altura_cm': 181.0, 'peso_kg': 82.4},
      ]);
      expect(auth.usuarioAtual!.userMetadata!['nascimento'], '2000-01-01');
      expect(resultados, [true]);
      expect(find.text('Editar Perfil'), findsNothing);
    });

    testWidgets('aceita ponto e guarda as medidas com uma casa', (
      tester,
    ) async {
      final auth = contaDaAna();
      await abrir(tester, auth);

      await preencher(tester, altura: '175.04', peso: '70,56');
      await tester.tap(find.text('Salvar alterações'));
      await tester.pumpAndSettle();

      expect(auth.perfisSalvos.single['altura_cm'], 175.0);
      expect(auth.perfisSalvos.single['peso_kg'], 70.6);
    });

    testWidgets('mostra "Salvando..." enquanto grava', (tester) async {
      final auth = contaDaAna()..atualizacaoPendente = Completer<void>();
      final resultados = await abrir(tester, auth);

      await tester.tap(find.text('Salvar alterações'));
      await tester.pump();
      expect(find.text('Salvando...'), findsOneWidget);

      auth.atualizacaoPendente!.complete();
      await tester.pumpAndSettle();
      expect(resultados, [true]);
    });

    testWidgets('com erro ao salvar, fica na tela e mostra a mensagem', (
      tester,
    ) async {
      final auth = contaDaAna()..erroAoAtualizar = Exception('sem rede');
      final resultados = await abrir(tester, auth);

      await preencher(tester, peso: '80');
      await tester.tap(find.text('Salvar alterações'));
      await tester.pumpAndSettle();

      expect(
        find.text('Não foi possível salvar. Verifique a conexão.'),
        findsOneWidget,
      );
      expect(find.text('Editar Perfil'), findsOneWidget);
      expect(find.text('Salvar alterações'), findsOneWidget);
      expect(textoDoCampo(tester, 2), '80');
      expect(resultados, isEmpty);
      expect(auth.usuarioAtual!.userMetadata!['peso_kg'], 70.5);
    });

    testWidgets('não salva com campos inválidos e mostra cada erro', (
      tester,
    ) async {
      final auth = contaDaAna();
      final resultados = await abrir(tester, auth);

      await preencher(tester, nome: '   ', altura: '99', peso: 'abc');
      await tester.tap(find.text('Salvar alterações'));
      await tester.pumpAndSettle();

      expect(find.text('Informe seu nome'), findsOneWidget);
      expect(find.textContaining('altura válida'), findsOneWidget);
      expect(find.textContaining('massa válida'), findsOneWidget);
      expect(auth.perfisSalvos, isEmpty);
      expect(resultados, isEmpty);
      expect(find.text('Editar Perfil'), findsOneWidget);
    });

    testWidgets('não aceita peso zero', (tester) async {
      final auth = contaDaAna();
      await abrir(tester, auth);

      await preencher(tester, peso: '0');
      await tester.tap(find.text('Salvar alterações'));
      await tester.pumpAndSettle();

      expect(find.textContaining('massa válida'), findsOneWidget);
      expect(auth.perfisSalvos, isEmpty);
    });

    testWidgets('os erros somem depois de corrigir e salvar', (tester) async {
      final auth = contaDaAna();
      await abrir(tester, auth);

      await preencher(tester, altura: '300');
      await tester.tap(find.text('Salvar alterações'));
      await tester.pumpAndSettle();
      expect(find.textContaining('altura válida'), findsOneWidget);

      await preencher(tester, altura: '180');
      await tester.tap(find.text('Salvar alterações'));
      await tester.pumpAndSettle();

      expect(find.textContaining('altura válida'), findsNothing);
      expect(auth.perfisSalvos.single['altura_cm'], 180.0);
    });

    testWidgets('a tecla de concluir do teclado salva', (tester) async {
      final auth = contaDaAna();
      await abrir(tester, auth);

      await tester.tap(campo(2));
      await tester.enterText(campo(2), '80');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(auth.perfisSalvos.single['peso_kg'], 80.0);
      expect(find.text('Editar Perfil'), findsNothing);
    });

    testWidgets('cancelar volta sem alterar nada', (tester) async {
      final auth = contaDaAna();
      final resultados = await abrir(tester, auth);

      await preencher(tester, nome: 'Outra pessoa');
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();

      expect(auth.perfisSalvos, isEmpty);
      expect(resultados, [null]);
      expect(find.text('Editar Perfil'), findsNothing);
    });
  });
}
