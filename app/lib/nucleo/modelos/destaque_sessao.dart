class DestaqueSessao {
  const DestaqueSessao({
    required this.versao,
    this.picoForcaN,
    this.melhorAlturaM,
  });

  final int versao;
  final double? picoForcaN;
  final double? melhorAlturaM;

  static DestaqueSessao? deLinha(Map<String, Object?> linha) {
    final versao = linha['versao_metricas'] as int?;
    if (versao == null) return null;
    return DestaqueSessao(
      versao: versao,
      picoForcaN: (linha['pico_forca_n'] as num?)?.toDouble(),
      melhorAlturaM: (linha['melhor_altura_m'] as num?)?.toDouble(),
    );
  }

  Map<String, Object?> paraLinha() => {
    'versao_metricas': versao,
    'pico_forca_n': picoForcaN,
    'melhor_altura_m': melhorAlturaM,
  };
}
