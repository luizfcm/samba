import 'package:wakelock_plus/wakelock_plus.dart';

/// Mantém a tela ligada enquanto o equipamento envia dados: com a tela apagada
/// ou o celular bloqueado, o Android pode atrasar ou cortar o Bluetooth.
///
/// Uma falha ao pedir ou liberar o bloqueio nunca interrompe a medição, e em
/// testes, sem a plataforma, as chamadas não fazem nada.
abstract final class TelaLigada {
  static Future<void> manter() async {
    try {
      await WakelockPlus.enable();
    } catch (_) {
      // A medição segue mesmo sem o bloqueio da tela.
    }
  }

  static Future<void> liberar() async {
    try {
      await WakelockPlus.disable();
    } catch (_) {
      // Nada a fazer: o Android libera a tela sozinho ao sair do app.
    }
  }
}
