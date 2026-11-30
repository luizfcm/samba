import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:samba_app/interface/core/app_colors.dart';
import 'package:samba_app/interface/core/widgets/samba_botao.dart';

/// O app usa o tema escuro, e as telas ficam sobre uma folha branca: é onde o
/// botão desativado sumia.
Widget app(Widget botao) => MaterialApp(
  theme: ThemeData.dark(),
  home: Scaffold(
    backgroundColor: Colors.white,
    body: Center(child: botao),
  ),
);

const _desativado = <WidgetState>{WidgetState.disabled};

void main() {
  group('SambaBotao', () {
    testWidgets('carregando mantém o fundo verde-limão e o texto legível', (
      tester,
    ) async {
      await tester.pumpWidget(
        app(
          SambaBotao(
            rotulo: 'Salvar Treino',
            rotuloCarregando: 'Salvando...',
            carregando: true,
            onPressed: () {},
          ),
        ),
      );

      final estilo = tester
          .widget<ElevatedButton>(find.byType(ElevatedButton))
          .style!;
      expect(
        estilo.backgroundColor!.resolve(_desativado),
        AppColors.verdeLimao,
      );
      expect(
        estilo.foregroundColor!.resolve(_desativado),
        AppColors.azulEscuro,
      );
      expect(find.text('Salvando...'), findsOneWidget);
      expect(find.text('Salvar Treino'), findsNothing);
    });

    testWidgets('desativado fica esmaecido, mas visível sobre o branco', (
      tester,
    ) async {
      await tester.pumpWidget(
        app(const SambaBotao(rotulo: 'Finalizar Medição', onPressed: null)),
      );

      final estilo = tester
          .widget<ElevatedButton>(find.byType(ElevatedButton))
          .style!;
      final fundo = estilo.backgroundColor!.resolve(_desativado)!;
      final texto = estilo.foregroundColor!.resolve(_desativado)!;
      expect(fundo.r, closeTo(AppColors.verdeLimao.r, 0.001));
      expect(fundo.a, greaterThan(0.3));
      expect(texto.r, closeTo(AppColors.azulEscuro.r, 0.001));
      expect(texto.a, greaterThan(0.3));
    });

    testWidgets('ativado usa as cores normais', (tester) async {
      await tester.pumpWidget(
        app(SambaBotao(rotulo: 'Salvar Treino', onPressed: () {})),
      );

      final estilo = tester
          .widget<ElevatedButton>(find.byType(ElevatedButton))
          .style!;
      expect(
        estilo.backgroundColor!.resolve(const <WidgetState>{}),
        AppColors.verdeLimao,
      );
      expect(
        estilo.foregroundColor!.resolve(const <WidgetState>{}),
        AppColors.azulEscuro,
      );
    });
  });

  group('SambaBotaoContorno', () {
    testWidgets('desativado mantém texto e borda visíveis sobre o branco', (
      tester,
    ) async {
      await tester.pumpWidget(
        app(const SambaBotaoContorno(rotulo: 'Exportar CSV', onPressed: null)),
      );

      final estilo = tester
          .widget<OutlinedButton>(find.byType(OutlinedButton))
          .style!;
      final texto = estilo.foregroundColor!.resolve(_desativado)!;
      final borda = estilo.side!.resolve(_desativado)!;
      expect(texto.r, closeTo(AppColors.azulEscuro.r, 0.001));
      expect(texto.a, greaterThan(0.3));
      expect(borda.color.a, greaterThan(0.3));
      expect(find.text('Exportar CSV'), findsOneWidget);
    });

    testWidgets('ativado usa o azul escuro cheio', (tester) async {
      await tester.pumpWidget(
        app(SambaBotaoContorno(rotulo: 'Exportar CSV', onPressed: () {})),
      );

      final estilo = tester
          .widget<OutlinedButton>(find.byType(OutlinedButton))
          .style!;
      expect(
        estilo.foregroundColor!.resolve(const <WidgetState>{}),
        AppColors.azulEscuro,
      );
      expect(
        estilo.side!.resolve(const <WidgetState>{})!.color,
        AppColors.azulEscuro,
      );
    });
  });
}
