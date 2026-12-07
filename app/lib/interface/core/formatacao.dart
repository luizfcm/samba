String formatarValor(double? valor, int casas, String unidade) {
  if (valor == null) return '—';
  final texto = valor.toStringAsFixed(casas).replaceAll('.', ',');
  return '$texto $unidade';
}

String formatarAlturaCm(double? alturaM) =>
    formatarValor(alturaM == null ? null : alturaM * 100, 1, 'cm');

String formatarNumeroCurto(double valor) {
  final arredondado = (valor * 10).round() / 10;
  return arredondado == arredondado.roundToDouble()
      ? arredondado.round().toString()
      : arredondado.toStringAsFixed(1).replaceAll('.', ',');
}
