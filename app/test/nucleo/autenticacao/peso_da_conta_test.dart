import 'package:flutter_test/flutter_test.dart';
import 'package:samba_app/nucleo/autenticacao/peso_da_conta.dart';

void main() {
  group('pesoDaConta', () {
    test('lê o peso decimal e o inteiro', () {
      expect(pesoDaConta({'peso_kg': 72.5}), 72.5);
      expect(pesoDaConta({'peso_kg': 80}), 80.0);
      expect(pesoDaConta({'peso_kg': 80}), isA<double>());
    });

    test('devolve nulo sem peso válido', () {
      for (final metadados in <Map<String, dynamic>?>[
        null,
        {},
        {'nome': 'Atleta'},
        {'peso_kg': null},
        {'peso_kg': '75'},
        {'peso_kg': 0},
        {'peso_kg': -70.0},
        {'peso_kg': double.nan},
        {'peso_kg': double.infinity},
      ]) {
        expect(pesoDaConta(metadados), isNull, reason: '$metadados');
      }
    });
  });
}
