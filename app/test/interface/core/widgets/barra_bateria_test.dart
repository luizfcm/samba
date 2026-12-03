import 'package:flutter_test/flutter_test.dart';
import 'package:samba_app/interface/core/widgets/barra_bateria.dart';

void main() {
  group('nivelBateria', () {
    test('divide a carga em quatro níveis', () {
      expect(nivelBateria(100), 4);
      expect(nivelBateria(76), 4);
      expect(nivelBateria(75), 3);
      expect(nivelBateria(26), 2);
      expect(nivelBateria(25), 1);
      expect(nivelBateria(1), 1);
      expect(nivelBateria(0), 0);
    });
  });
}
