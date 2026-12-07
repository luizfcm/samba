import 'package:flutter_test/flutter_test.dart';
import 'package:samba_app/interface/core/validacoes.dart';

void main() {
  group('lerNumero', () {
    test('aceita vírgula ou ponto e ignora espaços nas pontas', () {
      expect(lerNumero('70,5'), 70.5);
      expect(lerNumero('70.5'), 70.5);
      expect(lerNumero('  175 '), 175);
    });

    test('devolve nulo quando não é um número', () {
      expect(lerNumero(''), isNull);
      expect(lerNumero('   '), isNull);
      expect(lerNumero('abc'), isNull);
      expect(lerNumero('1,2,3'), isNull);
    });
  });

  group('alturaValida', () {
    test('vale de 100 a 250 cm, com os extremos', () {
      expect(alturaValida(100), isTrue);
      expect(alturaValida(178.5), isTrue);
      expect(alturaValida(250), isTrue);
      expect(alturaValida(99.9), isFalse);
      expect(alturaValida(250.1), isFalse);
    });

    test('rejeita nulo, NaN e infinito', () {
      expect(alturaValida(null), isFalse);
      expect(alturaValida(double.nan), isFalse);
      expect(alturaValida(double.infinity), isFalse);
    });
  });

  group('pesoValido', () {
    test('vale de 20 a 300 kg, com os extremos', () {
      expect(pesoValido(20), isTrue);
      expect(pesoValido(70.5), isTrue);
      expect(pesoValido(300), isTrue);
      expect(pesoValido(19.9), isFalse);
      expect(pesoValido(300.1), isFalse);
    });

    test('rejeita nulo, NaN e infinito', () {
      expect(pesoValido(null), isFalse);
      expect(pesoValido(double.nan), isFalse);
      expect(pesoValido(double.infinity), isFalse);
    });
  });
}
