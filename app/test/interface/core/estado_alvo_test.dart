import 'package:flutter_test/flutter_test.dart';
import 'package:samba_app/interface/core/app_colors.dart';
import 'package:samba_app/interface/core/estado_alvo.dart';

void main() {
  group('estadoDoAlvo', () {
    test('sem alvo ou sem força fica abaixo', () {
      expect(estadoDoAlvo(300, null), EstadoAlvo.abaixo);
      expect(estadoDoAlvo(null, 200), EstadoAlvo.abaixo);
      expect(estadoDoAlvo(300, 0), EstadoAlvo.abaixo);
    });

    test('abaixo do alvo', () {
      expect(estadoDoAlvo(0, 200), EstadoAlvo.abaixo);
      expect(estadoDoAlvo(199.9, 200), EstadoAlvo.abaixo);
    });

    test('atingido do alvo para cima, por mais que passe dele', () {
      expect(estadoDoAlvo(200, 200), EstadoAlvo.atingido);
      expect(estadoDoAlvo(215, 200), EstadoAlvo.atingido);
      expect(estadoDoAlvo(394, 200), EstadoAlvo.atingido);
    });
  });

  group('aparência', () {
    test('curva: branca antes do alvo e verde-limão depois', () {
      expect(EstadoAlvo.abaixo.corCurva, AppColors.branco);
      expect(EstadoAlvo.atingido.corCurva, AppColors.verdeLimao);
    });

    test('linha do alvo: verde-água antes e verde-limão depois', () {
      expect(EstadoAlvo.abaixo.corLinhaAlvo, AppColors.verdeAgua);
      expect(EstadoAlvo.atingido.corLinhaAlvo, AppColors.verdeLimao);
    });

    test('só mostra selo depois de atingir', () {
      expect(EstadoAlvo.abaixo.rotuloSelo, isNull);
      expect(EstadoAlvo.atingido.rotuloSelo, 'Atingido');
    });
  });
}
