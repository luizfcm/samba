import 'dart:math';

import '../../../nucleo/modelos/amostra_forca.dart';
import 'processador_exercicio.dart';
import 'validar_timestamps.dart';

const _gravidadeMs2 = 9.81;

double _mediana(List<double> valores) {
  final ordenados = List.of(valores)..sort();
  final meio = ordenados.length ~/ 2;
  return ordenados.length.isOdd
      ? ordenados[meio]
      : (ordenados[meio - 1] + ordenados[meio]) / 2;
}

class PontoSalto {
  const PontoSalto({
    required this.tempoS,
    required this.forcaN,
    required this.aceleracaoMs2,
    required this.velocidadeMs,
    required this.potenciaW,
  });

  /// Segundos desde a primeira amostra da série.
  final double tempoS;
  final double forcaN;
  final double aceleracaoMs2;
  final double velocidadeMs;
  final double potenciaW;
}

class ResultadoSaltoIndividual {
  ResultadoSaltoIndividual({
    required this.massaKg,
    required this.forcaConsistente,
    required this.inicioS,
    required this.decolagemS,
    required this.aterrissagemS,
    required this.tempoVooS,
    required this.velocidadeDecolagemMs,
    required this.potenciaMaximaW,
    required this.forcaMaximaN,
    required this.velocidadeMinimaMs,
    required this.tempoFrenagemS,
    required this.impulsoExcentricoNs,
    required this.rfdFrenagemNPorS,
    required this.impulsoConcentricoNs,
    required this.forcaMaximaConcentricaN,
    required this.potenciaMediaConcentricaW,
    required List<PontoSalto> pontos,
  }) : pontos = List.unmodifiable(pontos);

  /// Do repouso logo antes deste salto; é a usada na integração. Sem esse
  /// repouso, só o voo é medido: a massa e as demais métricas da força ficam
  /// nulas, os pontos ficam vazios e a força não é consistente.
  final double? massaKg;

  /// Falso quando a altura pela velocidade se afasta demais da altura pelo voo
  /// ou quando não há força medida: as métricas do tempo de voo não mudam.
  final bool forcaConsistente;
  final double? inicioS;
  final double decolagemS;
  final double aterrissagemS;
  final double tempoVooS;
  final double? velocidadeDecolagemMs;
  final double? potenciaMaximaW;
  final double? forcaMaximaN;

  /// Nulos também sem contramovimento: a velocidade não fica negativa ou não
  /// volta a zero antes da decolagem.
  final double? velocidadeMinimaMs;
  final double? tempoFrenagemS;
  final double? impulsoExcentricoNs;
  final double? rfdFrenagemNPorS;

  final double? impulsoConcentricoNs;
  final double? forcaMaximaConcentricaN;

  /// Nula se a propulsão tiver uma amostra só.
  final double? potenciaMediaConcentricaW;

  /// Do início do salto até a última amostra antes da decolagem.
  final List<PontoSalto> pontos;

  double get alturaVooM => _gravidadeMs2 * tempoVooS * tempoVooS / 8;

  /// Pelo tempo de voo, sem depender da força; [velocidadeDecolagemMs] vem da
  /// integração da força.
  double get velocidadeDecolagemVooMs => _gravidadeMs2 * tempoVooS / 2;
  double? get alturaVelocidadeM => switch (velocidadeDecolagemMs) {
    final velocidadeMs? => velocidadeMs * velocidadeMs / (2 * _gravidadeMs2),
    null => null,
  };
}

class ResultadoSalto {
  ResultadoSalto({
    required this.massaKg,
    required List<ResultadoSaltoIndividual> saltos,
  }) : saltos = List.unmodifiable(saltos);

  /// Mediana das massas dos saltos com repouso antes; sem nenhum, a do
  /// primeiro repouso estável. Nula quando não há repouso com a pessoa
  /// parada; então não há saltos.
  final double? massaKg;
  final List<ResultadoSaltoIndividual> saltos;

  double? get alturaMediaM {
    if (saltos.isEmpty) return null;
    var soma = 0.0;
    for (final salto in saltos) {
      soma += salto.alturaVooM;
    }
    return soma / saltos.length;
  }

  /// Decréscimo percentual em relação a repetir sempre a melhor altura pelo
  /// voo; nulo com menos de dois saltos.
  double? get indiceFadigaPercentual {
    if (saltos.length < 2) return null;
    var somaM = 0.0;
    for (final salto in saltos) {
      somaM += salto.alturaVooM;
    }
    return 100 * (1 - somaM / (melhorSalto!.alturaVooM * saltos.length));
  }

  /// Em empate, vale o primeiro salto.
  ResultadoSaltoIndividual? get melhorSalto {
    if (saltos.isEmpty) return null;
    var melhor = saltos.first;
    for (final salto in saltos) {
      if (salto.alturaVooM > melhor.alturaVooM) melhor = salto;
    }
    return melhor;
  }
}

class ProcessadorSalto implements ProcessadorExercicio<ResultadoSalto> {
  const ProcessadorSalto({
    this.duracaoJanelaPesoUs = 1000000,
    this.forcaMinimaRepousoN = 200,
    this.fracaoVoo = 0.1,
    this.duracaoMinimaVooUs = 100000,
    this.duracaoMaximaVooUs = 1000000,
    this.duracaoConfirmacaoAterrissagemUs = 20000,
    this.duracaoMinimaContatoUs = 100000,
    this.desviosInicioMovimento = 5,
    this.antecedenciaIntegracaoUs = 30000,
    this.diferencaMaximaAlturasPercentual = 15,
  });

  /// Duração das janelas estáveis que dão o peso: a do repouso antes de cada
  /// salto e a do primeiro repouso, usada para achar os voos.
  final int duracaoJanelaPesoUs;

  /// Média mínima do repouso, para não confundir a plataforma vazia com a
  /// pessoa parada.
  final double forcaMinimaRepousoN;
  final double fracaoVoo;
  final int duracaoMinimaVooUs;

  /// Trechos mais longos sem força são a pessoa fora da plataforma, não voo.
  final int duracaoMaximaVooUs;

  /// O voo só termina quando a força fica acima do limite de voo por esse
  /// tempo; a vibração da plataforma no voo cruza o limite por instantes.
  final int duracaoConfirmacaoAterrissagemUs;

  /// Um contato mais curto entre dois voos é vibração da plataforma, não um
  /// apoio entre saltos: os dois viram um voo só. O trecho depois do contato
  /// precisa durar [duracaoMinimaVooUs], para não unir o rebote logo após a
  /// aterrissagem.
  final int duracaoMinimaContatoUs;

  /// O movimento começa quando a força se afasta do peso mais que esse número
  /// de desvios padrão da janela do peso (Owen et al., 2014).
  final double desviosInicioMovimento;
  final int antecedenciaIntegracaoUs;

  /// Maior diferença entre a altura pela velocidade e a altura pelo voo, em
  /// porcentagem da altura pelo voo, para a força do salto ser consistente.
  final double diferencaMaximaAlturasPercentual;

  /// Sem um repouso estável na série, o resultado vem vazio. Todo voo vira um
  /// salto; a força só é medida com o peso do último repouso estável antes
  /// dele. O mapa de parâmetros não é usado.
  @override
  ResultadoSalto processar({
    required List<AmostraForca> amostras,
    required Map<String, double> parametros,
  }) {
    validarTimestamps(amostras);
    final primeiro = _primeiraJanelaEstavel(amostras);
    if (primeiro == null) {
      return ResultadoSalto(massaKg: null, saltos: const []);
    }

    final saltos = <ResultadoSaltoIndividual>[];
    final massasKg = <double>[];
    var limite = 0;
    for (final (decolagem, aterrissagem) in _encontrarVoos(
      amostras,
      primeiro.mediaN,
    )) {
      final busca = limite;
      limite = aterrissagem;
      final janela = _ultimaJanelaEstavel(amostras, busca, decolagem);
      if (janela == null) {
        saltos.add(_somenteVoo(amostras, decolagem, aterrissagem));
        continue;
      }
      final repouso = _repousoAntesDoMovimento(amostras, janela, decolagem);
      final inicio = _inicioIntegracao(amostras, repouso.movimento, busca);
      final massaKg = repouso.pesoN / _gravidadeMs2;
      massasKg.add(massaKg);
      saltos.add(
        _processarSalto(amostras, massaKg, inicio, decolagem, aterrissagem),
      );
    }

    return ResultadoSalto(
      massaKg: massasKg.isEmpty
          ? primeiro.mediaN / _gravidadeMs2
          : _mediana(massasKg),
      saltos: saltos,
    );
  }

  ResultadoSaltoIndividual _somenteVoo(
    List<AmostraForca> amostras,
    int decolagem,
    int aterrissagem,
  ) {
    final origemUs = amostras.first.timestampUs;
    final decolagemUs = amostras[decolagem].timestampUs;
    final aterrissagemUs = amostras[aterrissagem].timestampUs;
    return ResultadoSaltoIndividual(
      massaKg: null,
      forcaConsistente: false,
      inicioS: null,
      decolagemS: (decolagemUs - origemUs) / 1e6,
      aterrissagemS: (aterrissagemUs - origemUs) / 1e6,
      tempoVooS: (aterrissagemUs - decolagemUs) / 1e6,
      velocidadeDecolagemMs: null,
      potenciaMaximaW: null,
      forcaMaximaN: null,
      velocidadeMinimaMs: null,
      tempoFrenagemS: null,
      impulsoExcentricoNs: null,
      rfdFrenagemNPorS: null,
      impulsoConcentricoNs: null,
      forcaMaximaConcentricaN: null,
      potenciaMediaConcentricaW: null,
      pontos: const [],
    );
  }

  bool _estavel(double mediaN, double desvioN) =>
      mediaN > forcaMinimaRepousoN && desvioN < 0.02 * mediaN;

  /// Primeira janela de [duracaoJanelaPesoUs] com média acima de
  /// [forcaMinimaRepousoN] e desvio abaixo de 2% da média; [fim] é exclusivo.
  ({int inicio, int fim, double mediaN, double desvioN})?
  _primeiraJanelaEstavel(List<AmostraForca> amostras) {
    if (amostras.isEmpty ||
        amostras.last.timestampUs - amostras.first.timestampUs <
            duracaoJanelaPesoUs) {
      return null;
    }

    var somaN = 0.0;
    var somaQuadrados = 0.0;
    var fim = 0;
    for (
      var inicio = 0;
      amostras.last.timestampUs - amostras[inicio].timestampUs >=
          duracaoJanelaPesoUs;
      inicio++
    ) {
      final limiteUs = amostras[inicio].timestampUs + duracaoJanelaPesoUs;
      while (amostras[fim].timestampUs < limiteUs) {
        final forcaN = amostras[fim].forcaN;
        somaN += forcaN;
        somaQuadrados += forcaN * forcaN;
        fim++;
      }
      final quantidade = fim - inicio;
      final mediaN = somaN / quantidade;
      if (_estavel(
        mediaN,
        sqrt(max(0.0, somaQuadrados / quantidade - mediaN * mediaN)),
      )) {
        return _estatisticas(amostras, inicio, fim);
      }
      final saindoN = amostras[inicio].forcaN;
      somaN -= saindoN;
      somaQuadrados -= saindoN * saindoN;
    }
    return null;
  }

  /// A mesma janela de [_primeiraJanelaEstavel], mas a última que cabe em
  /// [de, ate), procurando de [ate] para trás.
  ({int inicio, int fim, double mediaN, double desvioN})? _ultimaJanelaEstavel(
    List<AmostraForca> amostras,
    int de,
    int ate,
  ) {
    if (ate - de < 2) return null;
    final ultimoUs = amostras[ate - 1].timestampUs;
    var inicio = ate - 1;
    while (inicio > de &&
        ultimoUs - amostras[inicio].timestampUs < duracaoJanelaPesoUs) {
      inicio--;
    }
    if (ultimoUs - amostras[inicio].timestampUs < duracaoJanelaPesoUs) {
      return null;
    }

    var somaN = 0.0;
    var somaQuadrados = 0.0;
    var fim = inicio;
    while (amostras[fim].timestampUs <
        amostras[inicio].timestampUs + duracaoJanelaPesoUs) {
      somaN += amostras[fim].forcaN;
      somaQuadrados += amostras[fim].forcaN * amostras[fim].forcaN;
      fim++;
    }
    while (true) {
      final quantidade = fim - inicio;
      final mediaN = somaN / quantidade;
      if (_estavel(
        mediaN,
        sqrt(max(0.0, somaQuadrados / quantidade - mediaN * mediaN)),
      )) {
        return _estatisticas(amostras, inicio, fim);
      }
      if (inicio == de) return null;
      inicio--;
      somaN += amostras[inicio].forcaN;
      somaQuadrados += amostras[inicio].forcaN * amostras[inicio].forcaN;
      final limiteUs = amostras[inicio].timestampUs + duracaoJanelaPesoUs;
      while (amostras[fim - 1].timestampUs >= limiteUs) {
        fim--;
        somaN -= amostras[fim].forcaN;
        somaQuadrados -= amostras[fim].forcaN * amostras[fim].forcaN;
      }
    }
  }

  /// Média e desvio exatos de [inicio, fim), sem o erro das somas corridas.
  ({int inicio, int fim, double mediaN, double desvioN}) _estatisticas(
    List<AmostraForca> amostras,
    int inicio,
    int fim,
  ) {
    var somaN = 0.0;
    for (var indice = inicio; indice < fim; indice++) {
      somaN += amostras[indice].forcaN;
    }
    final mediaN = somaN / (fim - inicio);
    var somaDesvios = 0.0;
    for (var indice = inicio; indice < fim; indice++) {
      final desvio = amostras[indice].forcaN - mediaN;
      somaDesvios += desvio * desvio;
    }
    return (
      inicio: inicio,
      fim: fim,
      mediaN: mediaN,
      desvioN: sqrt(somaDesvios / (fim - inicio)),
    );
  }

  /// Peso do repouso e primeira amostra do movimento. A janela achada para
  /// trás pode terminar já no começo do movimento, o que baixa o peso e infla
  /// o desvio; os dois são refeitos só com as amostras dela antes do movimento
  /// até o início do movimento parar de mudar.
  ({double pesoN, int movimento}) _repousoAntesDoMovimento(
    List<AmostraForca> amostras,
    ({int inicio, int fim, double mediaN, double desvioN}) janela,
    int decolagem,
  ) {
    int primeiroMovimento(double pesoN, double desvioN) {
      final limiarN = desviosInicioMovimento * desvioN;
      var indice = janela.inicio;
      while (indice < decolagem &&
          (amostras[indice].forcaN - pesoN).abs() <= limiarN) {
        indice++;
      }
      return indice;
    }

    var repouso = janela;
    var movimento = primeiroMovimento(repouso.mediaN, repouso.desvioN);
    while (movimento < repouso.fim && movimento - janela.inicio >= 2) {
      repouso = _estatisticas(amostras, janela.inicio, movimento);
      final anterior = movimento;
      movimento = primeiroMovimento(repouso.mediaN, repouso.desvioN);
      if (movimento >= anterior) break;
    }
    return (pesoN: repouso.mediaN, movimento: movimento);
  }

  /// Primeira amostra a até [antecedenciaIntegracaoUs] antes do [movimento],
  /// sem voltar para antes de [limite].
  int _inicioIntegracao(
    List<AmostraForca> amostras,
    int movimento,
    int limite,
  ) {
    final inicioUs = amostras[movimento].timestampUs - antecedenciaIntegracaoUs;
    var inicio = movimento;
    while (inicio > limite && amostras[inicio - 1].timestampUs >= inicioUs) {
      inicio--;
    }
    return inicio;
  }

  /// Pares (decolagem, aterrissagem); a aterrissagem é a primeira amostra do
  /// trecho que confirma o fim do voo. Um voo sem aterrissagem é ignorado, e
  /// a plataforma vazia no começo da série não conta como voo. Um trecho de
  /// pelo menos [duracaoMinimaVooUs] que começa menos de
  /// [duracaoMinimaContatoUs] depois do anterior é unido a ele antes de
  /// conferir a duração; os mais curtos, como o rebote da aterrissagem, não.
  List<(int, int)> _encontrarVoos(List<AmostraForca> amostras, double pesoN) {
    final limiarN = fracaoVoo * pesoN;
    final voos = <(int, int)>[];
    var apoiado = false;
    int? decolagem;
    int? aterrissagem;
    for (var indice = 0; indice < amostras.length; indice++) {
      if (amostras[indice].forcaN < limiarN) {
        if (!apoiado) continue;
        decolagem ??= indice;
        aterrissagem = null;
      } else if (decolagem == null) {
        apoiado = true;
      } else {
        aterrissagem ??= indice;
        if (amostras[indice].timestampUs - amostras[aterrissagem].timestampUs <
            duracaoConfirmacaoAterrissagemUs) {
          continue;
        }
        final duracaoUs =
            amostras[aterrissagem].timestampUs -
            amostras[decolagem].timestampUs;
        if (voos.isNotEmpty &&
            duracaoUs >= duracaoMinimaVooUs &&
            amostras[decolagem].timestampUs -
                    amostras[voos.last.$2].timestampUs <
                duracaoMinimaContatoUs) {
          voos.last = (voos.last.$1, aterrissagem);
        } else {
          voos.add((decolagem, aterrissagem));
        }
        decolagem = null;
        aterrissagem = null;
      }
    }
    return [
      for (final voo in voos)
        if (_duracaoValida(
          amostras[voo.$2].timestampUs - amostras[voo.$1].timestampUs,
        ))
          voo,
    ];
  }

  bool _duracaoValida(int duracaoUs) =>
      duracaoUs >= duracaoMinimaVooUs && duracaoUs <= duracaoMaximaVooUs;

  ResultadoSaltoIndividual _processarSalto(
    List<AmostraForca> amostras,
    double massaKg,
    int inicio,
    int decolagem,
    int aterrissagem,
  ) {
    final origemUs = amostras.first.timestampUs;
    double segundos(int indice) =>
        (amostras[indice].timestampUs - origemUs) / 1e6;

    final pontos = <PontoSalto>[];
    var velocidadeMs = 0.0;
    var aceleracaoAnteriorMs2 = 0.0;
    var potenciaMaximaW = double.negativeInfinity;
    var forcaMaximaN = double.negativeInfinity;
    for (var indice = inicio; indice < decolagem; indice++) {
      final forcaN = amostras[indice].forcaN;
      final aceleracaoMs2 = (forcaN - massaKg * _gravidadeMs2) / massaKg;
      if (indice > inicio) {
        final intervaloS =
            (amostras[indice].timestampUs - amostras[indice - 1].timestampUs) /
            1e6;
        velocidadeMs +=
            (aceleracaoAnteriorMs2 + aceleracaoMs2) / 2 * intervaloS;
      }
      final potenciaW = forcaN * velocidadeMs;
      pontos.add(
        PontoSalto(
          tempoS: segundos(indice),
          forcaN: forcaN,
          aceleracaoMs2: aceleracaoMs2,
          velocidadeMs: velocidadeMs,
          potenciaW: potenciaW,
        ),
      );
      aceleracaoAnteriorMs2 = aceleracaoMs2;
      potenciaMaximaW = max(potenciaMaximaW, potenciaW);
      forcaMaximaN = max(forcaMaximaN, forcaN);
    }

    final pesoN = massaKg * _gravidadeMs2;
    double integrar(int de, int ate, double Function(PontoSalto) valor) {
      var integral = 0.0;
      for (var indice = de + 1; indice <= ate; indice++) {
        final anterior = pontos[indice - 1];
        final atual = pontos[indice];
        integral +=
            (valor(anterior) + valor(atual)) /
            2 *
            (atual.tempoS - anterior.tempoS);
      }
      return integral;
    }

    var indiceMinimo = 0;
    for (var indice = 1; indice < pontos.length; indice++) {
      if (pontos[indice].velocidadeMs < pontos[indiceMinimo].velocidadeMs) {
        indiceMinimo = indice;
      }
    }
    int? pontoMaisBaixo;
    if (pontos[indiceMinimo].velocidadeMs < 0) {
      for (var indice = indiceMinimo + 1; indice < pontos.length; indice++) {
        if (pontos[indice].velocidadeMs >= 0) {
          pontoMaisBaixo = indice;
          break;
        }
      }
    }

    double? tempoFrenagemS;
    double? impulsoExcentricoNs;
    double? rfdFrenagemNPorS;
    if (pontoMaisBaixo != null) {
      final inicioFrenagem = pontos[indiceMinimo];
      final fimFrenagem = pontos[pontoMaisBaixo];
      tempoFrenagemS = fimFrenagem.tempoS - inicioFrenagem.tempoS;
      impulsoExcentricoNs = integrar(
        indiceMinimo,
        pontoMaisBaixo,
        (ponto) => ponto.forcaN - pesoN,
      );
      rfdFrenagemNPorS =
          (fimFrenagem.forcaN - inicioFrenagem.forcaN) / tempoFrenagemS;
    }

    final inicioPropulsao = pontoMaisBaixo ?? 0;
    final fimPropulsao = pontos.length - 1;
    final duracaoPropulsaoS =
        pontos[fimPropulsao].tempoS - pontos[inicioPropulsao].tempoS;
    var forcaMaximaConcentricaN = double.negativeInfinity;
    for (var indice = inicioPropulsao; indice <= fimPropulsao; indice++) {
      forcaMaximaConcentricaN = max(
        forcaMaximaConcentricaN,
        pontos[indice].forcaN,
      );
    }

    final tempoVooS =
        (amostras[aterrissagem].timestampUs - amostras[decolagem].timestampUs) /
        1e6;
    final alturaVooM = _gravidadeMs2 * tempoVooS * tempoVooS / 8;
    final alturaVelocidadeM = velocidadeMs * velocidadeMs / (2 * _gravidadeMs2);

    return ResultadoSaltoIndividual(
      massaKg: massaKg,
      forcaConsistente:
          velocidadeMs > 0 &&
          (alturaVelocidadeM - alturaVooM).abs() <=
              diferencaMaximaAlturasPercentual / 100 * alturaVooM,
      inicioS: segundos(inicio),
      decolagemS: segundos(decolagem),
      aterrissagemS: segundos(aterrissagem),
      tempoVooS: tempoVooS,
      velocidadeDecolagemMs: velocidadeMs,
      potenciaMaximaW: potenciaMaximaW,
      forcaMaximaN: forcaMaximaN,
      velocidadeMinimaMs: pontoMaisBaixo == null
          ? null
          : pontos[indiceMinimo].velocidadeMs,
      tempoFrenagemS: tempoFrenagemS,
      impulsoExcentricoNs: impulsoExcentricoNs,
      rfdFrenagemNPorS: rfdFrenagemNPorS,
      impulsoConcentricoNs: integrar(
        inicioPropulsao,
        fimPropulsao,
        (ponto) => ponto.forcaN - pesoN,
      ),
      forcaMaximaConcentricaN: forcaMaximaConcentricaN,
      potenciaMediaConcentricaW: duracaoPropulsaoS > 0
          ? integrar(
                  inicioPropulsao,
                  fimPropulsao,
                  (ponto) => ponto.potenciaW,
                ) /
                duracaoPropulsaoS
          : null,
      pontos: pontos,
    );
  }
}
