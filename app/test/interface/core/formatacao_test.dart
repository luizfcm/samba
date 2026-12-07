import 'package:flutter_test/flutter_test.dart';
import 'package:samba_app/interface/core/formatacao.dart';

void main() {
  group('formatarAlturaCm', () {
    test('converte metros em cm com uma casa e vírgula', () {
      expect(formatarAlturaCm(0.1962), '19,6 cm');
      expect(formatarAlturaCm(0.4237), '42,4 cm');
      expect(formatarAlturaCm(0.2), '20,0 cm');
    });

    test('mostra travessão sem valor', () {
      expect(formatarAlturaCm(null), '—');
    });
  });

  group('formatarNumeroCurto', () {
    test('não mostra casas quando o número é inteiro', () {
      expect(formatarNumeroCurto(175), '175');
      expect(formatarNumeroCurto(75.0), '75');
      expect(formatarNumeroCurto(70.04), '70');
    });

    test('mostra uma casa com vírgula nos demais casos', () {
      expect(formatarNumeroCurto(70.5), '70,5');
      expect(formatarNumeroCurto(70.56), '70,6');
    });
  });
}
