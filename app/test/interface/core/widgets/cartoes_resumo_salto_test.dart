import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:samba_app/funcionalidades/medicao/aplicacao/resumo_sessao.dart';
import 'package:samba_app/interface/core/widgets/cartoes_resumo.dart';

const _semMassa = 'informe sua massa corporal no perfil';

ResumoSalto _salto({
  double? melhorAlturaM = 0.352,
  double? potenciaEstimadaW = 3450.4,
  int saltos = 3,
}) => ResumoSalto(
  melhorAlturaM: melhorAlturaM,
  alturaMediaM: 0.331,
  saltos: saltos,
  massaKg: 72.4,
  indiceFadigaPercentual: 6.2,
  tempoVooS: 0.536,
  velocidadeDecolagemMs: 2.63,
  potenciaEstimadaW: potenciaEstimadaW,
);

Future<void> _mostrar(
  WidgetTester tester,
  ResumoSessao resumo, {
  String destaque = '35,2 cm',
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: CartoesResumo(resumo: resumo, destaque: destaque),
        ),
      ),
    ),
  );
}

void main() {
  group('CartoesResumo: salto', () {
    testWidgets('mostra os seis cartões calculados pelo tempo de voo', (
      tester,
    ) async {
      await _mostrar(tester, _salto());

      expect(find.text('Altura do salto'), findsOneWidget);
      expect(find.text('35,2 cm'), findsOneWidget);
      expect(find.text('Altura média'), findsOneWidget);
      expect(find.text('33,1 cm'), findsOneWidget);
      expect(find.text('Velocidade de decolagem'), findsOneWidget);
      expect(find.text('2,63 m/s'), findsOneWidget);
      expect(find.text('Potência estimada'), findsOneWidget);
      expect(find.text('3450 W'), findsOneWidget);
      expect(
        find.text('potência de pico estimada · melhor salto'),
        findsOneWidget,
      );
      expect(find.text('Índice de fadiga'), findsOneWidget);
      expect(find.text('6,2 %'), findsOneWidget);
      expect(find.text('Tempo de voo'), findsOneWidget);
      expect(find.text('0,54 s'), findsOneWidget);
    });

    testWidgets('usa o singular com um salto e o plural com mais', (
      tester,
    ) async {
      await _mostrar(tester, _salto(saltos: 1));
      expect(find.text('melhor de 1 salto'), findsOneWidget);
      expect(find.text('média de 1 salto'), findsOneWidget);

      await _mostrar(tester, _salto(saltos: 2));
      expect(find.text('melhor de 2 saltos'), findsOneWidget);
      expect(find.text('média de 2 saltos'), findsOneWidget);
    });

    testWidgets('não mostra as métricas que dependem da força', (tester) async {
      await _mostrar(tester, _salto());

      expect(find.text('Massa corporal'), findsNothing);
      expect(find.text('Potência média concêntrica'), findsNothing);
      expect(find.text('Impulso concêntrico'), findsNothing);
      expect(find.text('Tempo de frenagem'), findsNothing);
      expect(find.text('RFD de frenagem'), findsNothing);
    });

    testWidgets('sem massa na conta, o cartão de potência pede o peso', (
      tester,
    ) async {
      await _mostrar(tester, _salto(potenciaEstimadaW: null));

      expect(find.text('Potência estimada'), findsOneWidget);
      expect(find.text(_semMassa), findsOneWidget);
      expect(find.text('3450 W'), findsNothing);
    });

    testWidgets('com a potência calculada, não pede o peso', (tester) async {
      await _mostrar(tester, _salto());

      expect(find.text(_semMassa), findsNothing);
    });

    testWidgets('sem salto válido, não pede o peso e mostra travessão', (
      tester,
    ) async {
      await _mostrar(
        tester,
        _salto(melhorAlturaM: null, potenciaEstimadaW: null),
        destaque: '—',
      );

      expect(find.text(_semMassa), findsNothing);
      expect(find.text('Potência estimada'), findsOneWidget);
    });
  });

  group('CartoesResumo: isometria', () {
    testWidgets('mostra o destaque no cartão de força de pico', (tester) async {
      await _mostrar(
        tester,
        const ResumoIsometria(maiorPicoN: 812, mediaPicosN: 790, repeticoes: 3),
        destaque: '812 N',
      );

      expect(find.text('Força de Pico'), findsOneWidget);
      expect(find.text('812 N'), findsOneWidget);
      expect(find.text('Média dos picos'), findsOneWidget);
      expect(find.text('790 N'), findsOneWidget);
    });
  });

  group('CartoesResumo: sessão não processada', () {
    testWidgets('mostra o motivo no lugar dos cartões', (tester) async {
      await _mostrar(
        tester,
        const ResumoNaoProcessado('A medição terminou antes de registrar.'),
      );

      expect(
        find.text('A medição terminou antes de registrar.'),
        findsOneWidget,
      );
      expect(find.text('Altura do salto'), findsNothing);
    });
  });
}
