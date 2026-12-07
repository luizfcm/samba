/// Peso em kg guardado em 'peso_kg' nos metadados da conta; nulo quando
/// ausente, não numérico, não finito ou não positivo.
double? pesoDaConta(Map<String, dynamic>? metadados) {
  final peso = metadados?['peso_kg'];
  if (peso is! num || !peso.isFinite || peso <= 0) return null;
  return peso.toDouble();
}
