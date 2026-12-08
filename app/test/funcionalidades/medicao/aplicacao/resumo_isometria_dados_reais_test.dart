import 'package:flutter_test/flutter_test.dart';
import 'package:samba_app/funcionalidades/medicao/aplicacao/resumo_sessao.dart';
import 'package:samba_app/funcionalidades/medicao/dominio/exercicio.dart';
import 'package:samba_app/funcionalidades/medicao/dominio/sessao_medicao.dart';

import '../dominio/processador_salto_dados_reais_test.dart' show lerColeta;

ResumoIsometria resumirColeta(String nome, Exercicio exercicio) {
  final sessao = SessaoMedicao(exercicio: exercicio);
  lerColeta(nome).forEach(sessao.adicionarAmostra);
  return resumirSessao(sessao) as ResumoIsometria;
}

void main() {
  group('resumirSessao', () {
    for (final (nome, exercicio, repeticoes, picoN, mediaPicosN, rfdNPorS) in [
      (
        'samba_extensora_2026-12-07_21-25-34.csv',
        Exercicio.extensora,
        10,
        813.0,
        643.4,
        2185.1,
      ),
      (
        'samba_remada_2026-12-07_21-32-25.csv',
        Exercicio.remada,
        10,
        245.6,
        217.5,
        524.1,
      ),
      (
        'samba_remada_2026-12-07_21-33-47.csv',
        Exercicio.remada,
        7,
        454.2,
        292.3,
        2702.0,
      ),
    ]) {
      test('resume a isometria da coleta $nome', () {
        final resumo = resumirColeta(nome, exercicio);

        expect(resumo.repeticoes, repeticoes);
        expect(resumo.maiorPicoN, closeTo(picoN, 0.5));
        expect(resumo.mediaPicosN, closeTo(mediaPicosN, 0.5));
        expect(resumo.rfdMaximaNPorS, closeTo(rfdNPorS, rfdNPorS * 0.01));
      });
    }
  });
}
