import '../../../nucleo/modelos/amostra_forca.dart';
import '../../../nucleo/modelos/destaque_sessao.dart';
import '../dominio/exercicio.dart';
import '../dominio/processador_isometria.dart';
import '../dominio/processador_salto.dart';
import '../dominio/sessao_medicao.dart';

sealed class ResumoSessao {
  const ResumoSessao();
}

class ResumoIsometria extends ResumoSessao {
  const ResumoIsometria({
    required this.maiorPicoN,
    required this.mediaPicosN,
    required this.repeticoes,
    this.rfdMaximaNPorS,
    this.rfdMaximaPercentualPorS,
    this.forcaSustentadaN,
    this.coeficienteVariacaoPercentual,
  });

  final double maiorPicoN;
  final double? mediaPicosN;
  final int repeticoes;

  /// Da repetição de maior pico; nulos sem repetições ou sem valor nela.
  final double? rfdMaximaNPorS;
  final double? rfdMaximaPercentualPorS;
  final double? forcaSustentadaN;
  final double? coeficienteVariacaoPercentual;
}

class ResumoSalto extends ResumoSessao {
  const ResumoSalto({
    required this.melhorAlturaM,
    required this.alturaMediaM,
    required this.saltos,
    required this.massaKg,
    this.indiceFadigaPercentual,
    this.potenciaMediaConcentricaW,
    this.impulsoConcentricoNs,
    this.tempoFrenagemS,
    this.rfdFrenagemNPorS,
    this.saltosComForcaInconsistente = 0,
    this.tempoVooS,
    this.velocidadeDecolagemMs,
    this.potenciaEstimadaW,
  });

  /// Altura pelo tempo de voo; nula quando não há saltos.
  final double? melhorAlturaM;
  final double? alturaMediaM;
  final int saltos;
  final double massaKg;
  final double? indiceFadigaPercentual;

  /// Do melhor salto; nulos sem saltos ou sem valor nele.
  final double? potenciaMediaConcentricaW;
  final double? impulsoConcentricoNs;
  final double? tempoFrenagemS;
  final double? rfdFrenagemNPorS;

  /// Saltos em que a força não confere com o tempo de voo; com algum, as
  /// métricas da força pedem um aviso, e as alturas pelo voo continuam válidas.
  final int saltosComForcaInconsistente;

  /// Do melhor salto e só pelo tempo de voo, sem depender da força; nulos sem
  /// saltos.
  final double? tempoVooS;
  final double? velocidadeDecolagemMs;

  /// Potência de pico estimada pela altura do voo e pela massa informada na
  /// conta, não pela medida na plataforma; nula sem salto ou sem massa.
  final double? potenciaEstimadaW;
}

class ResumoNaoProcessado extends ResumoSessao {
  const ResumoNaoProcessado(this.motivo);

  final String motivo;
}

/// Uma sessão sem dados suficientes vira [ResumoNaoProcessado], com o motivo
/// para o usuário. [massaCorporalKg] é a informada na conta e só entra na
/// potência estimada do salto; zero ou negativa conta como ausente.
ResumoSessao resumirSessao(SessaoMedicao sessao, {double? massaCorporalKg}) =>
    switch (sessao.exercicio) {
      Exercicio.remada ||
      Exercicio.extensora => _resumirIsometria(sessao.amostras),
      Exercicio.salto => _resumirSalto(sessao.amostras, massaCorporalKg),
      Exercicio.terra => const ResumoNaoProcessado(
        'Não há processamento para o terra.',
      ),
    };

ResumoSessao _resumirIsometria(List<AmostraForca> amostras) {
  final resultado = const ProcessadorIsometria().processar(
    amostras: amostras,
    parametros: const {},
  );
  final metricas = resultado.metricas;
  if (metricas == null) {
    return const ResumoNaoProcessado(
      'A medição terminou antes de registrar dados suficientes.',
    );
  }
  ResultadoRepeticao? melhor;
  for (final repeticao in resultado.repeticoes) {
    if (melhor == null || repeticao.picoN > melhor.picoN) melhor = repeticao;
  }
  return ResumoIsometria(
    maiorPicoN: metricas.forcaMaximaN,
    mediaPicosN: resultado.mediaPicosN,
    repeticoes: resultado.repeticoes.length,
    rfdMaximaNPorS: melhor?.rfdMaxima.rfdNPorS,
    rfdMaximaPercentualPorS: melhor?.rfdMaxima.rfdPercentualPorS,
    forcaSustentadaN: melhor?.forcaSustentadaN,
    coeficienteVariacaoPercentual: melhor?.coeficienteVariacaoPercentual,
  );
}

ResumoSessao _resumirSalto(
  List<AmostraForca> amostras,
  double? massaCorporalKg,
) {
  const processador = ProcessadorSalto();
  final resultado = processador.processar(
    amostras: amostras,
    parametros: const {},
  );
  final massaKg = resultado.massaKg;
  if (massaKg == null) {
    final duracaoUs = amostras.length < 2
        ? 0
        : amostras.last.timestampUs - amostras.first.timestampUs;
    return ResumoNaoProcessado(
      duracaoUs < processador.duracaoJanelaPesoUs
          ? 'A medição terminou antes do primeiro segundo parado na plataforma.'
          : 'Não houve um momento com a pessoa parada na plataforma para '
                'estimar a massa. Faça a tara com a plataforma vazia e fique '
                'parado por 5 s antes de saltar.',
    );
  }
  final melhor = resultado.melhorSalto;
  return ResumoSalto(
    melhorAlturaM: melhor?.alturaVooM,
    alturaMediaM: resultado.alturaMediaM,
    saltos: resultado.saltos.length,
    massaKg: massaKg,
    indiceFadigaPercentual: resultado.indiceFadigaPercentual,
    potenciaMediaConcentricaW: melhor?.potenciaMediaConcentricaW,
    impulsoConcentricoNs: melhor?.impulsoConcentricoNs,
    tempoFrenagemS: melhor?.tempoFrenagemS,
    rfdFrenagemNPorS: melhor?.rfdFrenagemNPorS,
    saltosComForcaInconsistente: resultado.saltos
        .where((salto) => !salto.forcaConsistente)
        .length,
    tempoVooS: melhor?.tempoVooS,
    velocidadeDecolagemMs: melhor?.velocidadeDecolagemVooMs,
    potenciaEstimadaW: melhor == null
        ? null
        : _potenciaSayersW(melhor.alturaVooM, massaCorporalKg),
  );
}

/// Potência de pico estimada pela altura do salto com contramovimento:
/// Sayers et al., 1999, Med Sci Sports Exerc 31(4):572-577.
double? _potenciaSayersW(double alturaM, double? massaKg) {
  if (massaKg == null || !(massaKg > 0) || !massaKg.isFinite) return null;
  return 60.7 * alturaM * 100 + 45.3 * massaKg - 2055;
}

/// Maior pico em N na isometria e melhor altura em cm no salto; travessão
/// quando não há valor.
String valorDestaque(ResumoSessao resumo) =>
    formatarDestaque(destaqueDoResumo(resumo));

// Incrementar quando a definição do pico ou da altura persistidos mudar.
const versaoMetricasAtual = 1;

DestaqueSessao destaqueDoResumo(ResumoSessao resumo) => DestaqueSessao(
  versao: versaoMetricasAtual,
  picoForcaN: switch (resumo) {
    ResumoIsometria(:final maiorPicoN) when maiorPicoN.isFinite => maiorPicoN,
    _ => null,
  },
  melhorAlturaM: switch (resumo) {
    ResumoSalto(melhorAlturaM: final altura?) when altura.isFinite => altura,
    _ => null,
  },
);

String formatarDestaque(DestaqueSessao? destaque) {
  final pico = destaque?.picoForcaN;
  if (pico != null) return '${pico.round()} N';
  final altura = destaque?.melhorAlturaM;
  if (altura == null) return '—';
  return '${(altura * 100).toStringAsFixed(1).replaceAll('.', ',')} cm';
}
