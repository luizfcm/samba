import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:samba_app/funcionalidades/perfil/aplicacao/perfil_atleta.dart';
import 'package:samba_app/interface/views/editar_perfil_view.dart';

const _ana = DadosAtleta(
  nome: 'Ana',
  email: 'ana@exemplo.com',
  alturaCm: 175,
  pesoKg: 70.5,
);

/// Abre a edição por cima de uma tela, como no app, e guarda o que ela devolve
/// ao fechar.
Future<List<bool?>> abrir(WidgetTester tester, PerfilAtleta perfil) async {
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
                  builder: (_) => EditarPerfilView(perfil: perfil),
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
  String? email,
  String? altura,
  String? peso,
}) async {
  if (nome != null) await tester.enterText(campo(0), nome);
  if (email != null) await tester.enterText(campo(1), email);
  if (altura != null) await tester.enterText(campo(2), altura);
  if (peso != null) await tester.enterText(campo(3), peso);
}

void main() {
  group('EditarPerfilView', () {
    testWidgets('mostra os dados atuais nos campos', (tester) async {
      await abrir(tester, PerfilAtleta(dados: _ana));

      expect(textoDoCampo(tester, 0), 'Ana');
      expect(textoDoCampo(tester, 1), 'ana@exemplo.com');
      expect(textoDoCampo(tester, 2), '175');
      expect(textoDoCampo(tester, 3), '70,5');
    });

    testWidgets('salva os dados editados e volta', (tester) async {
      final perfil = PerfilAtleta(dados: _ana);
      final resultados = await abrir(tester, perfil);

      await preencher(
        tester,
        nome: '  Bruno Lima ',
        email: 'bruno@exemplo.com',
        altura: '181',
        peso: '82,4',
      );
      await tester.tap(find.text('Salvar alterações'));
      await tester.pumpAndSettle();

      expect(
        perfil.dados,
        const DadosAtleta(
          nome: 'Bruno Lima',
          email: 'bruno@exemplo.com',
          alturaCm: 181,
          pesoKg: 82.4,
        ),
      );
      expect(resultados, [true]);
      expect(find.text('Editar Perfil'), findsNothing);
    });

    testWidgets('aceita ponto e guarda as medidas com uma casa', (
      tester,
    ) async {
      final perfil = PerfilAtleta(dados: _ana);
      await abrir(tester, perfil);

      await preencher(tester, altura: '175.04', peso: '70,56');
      await tester.tap(find.text('Salvar alterações'));
      await tester.pumpAndSettle();

      expect(perfil.dados.alturaCm, 175.0);
      expect(perfil.dados.pesoKg, 70.6);
    });

    testWidgets('não salva com campos inválidos e mostra cada erro', (
      tester,
    ) async {
      final perfil = PerfilAtleta(dados: _ana);
      final resultados = await abrir(tester, perfil);

      await preencher(
        tester,
        nome: '   ',
        email: 'sem-arroba',
        altura: '99',
        peso: 'abc',
      );
      await tester.tap(find.text('Salvar alterações'));
      await tester.pumpAndSettle();

      expect(find.text('Informe seu nome'), findsOneWidget);
      expect(find.text('Informe um e-mail válido'), findsOneWidget);
      expect(find.textContaining('altura válida'), findsOneWidget);
      expect(find.textContaining('massa válida'), findsOneWidget);
      expect(perfil.dados, _ana);
      expect(resultados, isEmpty);
      expect(find.text('Editar Perfil'), findsOneWidget);
    });

    testWidgets('os erros somem depois de corrigir e salvar', (tester) async {
      final perfil = PerfilAtleta(dados: _ana);
      await abrir(tester, perfil);

      await preencher(tester, altura: '300');
      await tester.tap(find.text('Salvar alterações'));
      await tester.pumpAndSettle();
      expect(find.textContaining('altura válida'), findsOneWidget);

      await preencher(tester, altura: '180');
      await tester.tap(find.text('Salvar alterações'));
      await tester.pumpAndSettle();

      expect(find.textContaining('altura válida'), findsNothing);
      expect(perfil.dados.alturaCm, 180);
    });

    testWidgets('a tecla de concluir do teclado salva', (tester) async {
      final perfil = PerfilAtleta(dados: _ana);
      await abrir(tester, perfil);

      await tester.tap(campo(3));
      await tester.enterText(campo(3), '80');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(perfil.dados.pesoKg, 80);
      expect(find.text('Editar Perfil'), findsNothing);
    });

    testWidgets('cancelar volta sem alterar nada', (tester) async {
      final perfil = PerfilAtleta(dados: _ana);
      final resultados = await abrir(tester, perfil);

      await preencher(tester, nome: 'Outra pessoa');
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();

      expect(perfil.dados, _ana);
      expect(resultados, [null]);
      expect(find.text('Editar Perfil'), findsNothing);
    });
  });
}
