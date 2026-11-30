import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:samba_app/nucleo/ble/estado_bateria.dart';

import 'pacotes_bateria.dart';
import 'pacotes_firmware.dart';

void main() {
  group('EstadoBateria.decodificar', () {
    test('lê todos os campos do pacote do firmware', () {
      final bateria = EstadoBateria.decodificar(bytesHex(bateriaFirmware));

      expect(bateria.versao, 1);
      expect(bateria.inaOk, isTrue);
      expect(bateria.tensaoMv, 11800);
      expect(bateria.tensaoV, closeTo(11.8, 1e-9));
      expect(bateria.correnteDmA, 1500);
      expect(bateria.correnteA, closeTo(0.15, 1e-9));
      expect(bateria.potenciaMw, 1770);
      expect(bateria.potenciaW, closeTo(1.77, 1e-9));
      expect(bateria.cargaPercentual, 62);
      expect(bateria.autonomiaMinutos, 95);
      expect(bateria.consumidoMah, 340);
      expect(bateria.socPelaTensao, isFalse);
      expect(bateria.fraca, isFalse);
      expect(bateria.critica, isFalse);
      expect(bateria.semBateria, isFalse);
      expect(bateria.estouro, isFalse);
    });

    test('o montador do teste produz os mesmos bytes do firmware', () {
      expect(pacoteBateria(), bytesHex(bateriaFirmware));
    });

    test('a corrente é com sinal e a potência, sem sinal', () {
      final carregando = EstadoBateria.decodificar(
        pacoteBateria(correnteDmA: -1500),
      );
      expect(carregando.correnteDmA, -1500);
      expect(carregando.correnteA, closeTo(-0.15, 1e-9));

      final limites = EstadoBateria.decodificar(
        pacoteBateria(correnteDmA: -32768, potenciaMw: 40000),
      );
      expect(limites.correnteDmA, -32768);
      expect(limites.potenciaMw, 40000);
    });

    test('cada bit de flags liga o seu indicador', () {
      EstadoBateria com(int flags) =>
          EstadoBateria.decodificar(pacoteBateria(flags: flags));

      expect(com(bitInaOk).inaOk, isTrue);
      expect(com(bitSocPelaTensao).socPelaTensao, isTrue);
      expect(com(bitFraca).fraca, isTrue);
      expect(com(bitCritica).critica, isTrue);
      expect(com(bitSemBateria).semBateria, isTrue);
      expect(com(bitEstouro).estouro, isTrue);

      final apenasFraca = com(bitInaOk | bitFraca);
      expect(apenasFraca.fraca, isTrue);
      expect(apenasFraca.critica, isFalse);
      expect(apenasFraca.semBateria, isFalse);
    });

    test('carga 255 e autonomia 65535 são desconhecidas', () {
      final bateria = EstadoBateria.decodificar(
        pacoteBateria(cargaPct: 255, autonomiaMin: 65535),
      );
      expect(bateria.cargaBruta, 255);
      expect(bateria.cargaPercentual, isNull);
      expect(bateria.autonomiaBruta, 65535);
      expect(bateria.autonomiaMinutos, isNull);
    });

    test('aceita carga de 0 a 100', () {
      expect(
        EstadoBateria.decodificar(pacoteBateria(cargaPct: 0)).cargaPercentual,
        0,
      );
      expect(
        EstadoBateria.decodificar(pacoteBateria(cargaPct: 100)).cargaPercentual,
        100,
      );
    });

    test('sem bateria (placa no USB) a carga é desconhecida', () {
      final bateria = EstadoBateria.decodificar(
        pacoteBateria(flags: bitInaOk | bitSemBateria, cargaPct: 50),
      );
      expect(bateria.semBateria, isTrue);
      expect(bateria.cargaPercentual, isNull);
    });

    test('sem o INA226 a carga é desconhecida', () {
      final bateria = EstadoBateria.decodificar(
        pacoteBateria(flags: 0, cargaPct: 50),
      );
      expect(bateria.inaOk, isFalse);
      expect(bateria.cargaPercentual, isNull);
    });

    test('rejeita tamanho diferente de 13 bytes', () {
      expect(
        () => EstadoBateria.decodificar(Uint8List(0)),
        throwsFormatException,
      );
      expect(
        () => EstadoBateria.decodificar(pacoteBateria().sublist(0, 12)),
        throwsFormatException,
      );
      expect(
        () => EstadoBateria.decodificar(
          Uint8List.fromList([...pacoteBateria(), 0]),
        ),
        throwsFormatException,
      );
    });

    test('rejeita versão que o app não conhece', () {
      expect(
        () => EstadoBateria.decodificar(pacoteBateria(versao: 2)),
        throwsFormatException,
      );
      expect(
        () => EstadoBateria.decodificar(pacoteBateria(versao: 0)),
        throwsFormatException,
      );
    });

    test('rejeita carga acima de 100 que não seja 255', () {
      expect(
        () => EstadoBateria.decodificar(pacoteBateria(cargaPct: 101)),
        throwsFormatException,
      );
      expect(
        () => EstadoBateria.decodificar(pacoteBateria(cargaPct: 254)),
        throwsFormatException,
      );
    });
  });
}
