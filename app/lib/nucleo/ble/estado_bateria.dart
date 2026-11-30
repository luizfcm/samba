import 'dart:typed_data';

import 'bits_bateria.dart';

/// Característica Bateria (1d770005-...), de 13 bytes em little-endian,
/// enviada pelo firmware com a medição do INA226.
class EstadoBateria {
  const EstadoBateria({
    required this.versao,
    required this.flags,
    required this.tensaoMv,
    required this.correnteDmA,
    required this.potenciaMw,
    required this.cargaBruta,
    required this.autonomiaBruta,
    required this.consumidoMah,
  });

  static const int tamanho = 13;
  static const int versaoSuportada = 1;

  /// Valor de carga que o firmware envia quando não sabe a carga.
  static const int cargaDesconhecida = 255;

  /// Valor de autonomia que o firmware envia quando não sabe a autonomia.
  static const int autonomiaDesconhecida = 65535;

  final int versao;
  final int flags;
  final int tensaoMv;

  /// Corrente com sinal, em décimos de miliampère.
  final int correnteDmA;
  final int potenciaMw;

  /// Carga como veio no pacote, com 255 para desconhecida. Prefira
  /// [cargaPercentual].
  final int cargaBruta;

  /// Autonomia como veio no pacote, com 65535 para desconhecida. Prefira
  /// [autonomiaMinutos].
  final int autonomiaBruta;
  final int consumidoMah;

  bool get inaOk => flags & BitsBateria.inaOk != 0;

  /// A carga foi estimada pela tensão, e não pelo contador de carga.
  bool get socPelaTensao => flags & BitsBateria.socPelaTensao != 0;
  bool get fraca => flags & BitsBateria.fraca != 0;
  bool get critica => flags & BitsBateria.critica != 0;

  /// A placa está no USB, sem a bateria.
  bool get semBateria => flags & BitsBateria.semBateria != 0;
  bool get estouro => flags & BitsBateria.estouro != 0;

  double get tensaoV => tensaoMv / 1000;
  double get correnteA => correnteDmA / 10000;
  double get potenciaW => potenciaMw / 1000;

  /// Carga de 0 a 100, ou nula quando não é conhecida: sem bateria, sem o
  /// INA226 ou com o firmware ainda sem estimativa.
  int? get cargaPercentual =>
      semBateria || !inaOk || cargaBruta == cargaDesconhecida
      ? null
      : cargaBruta;

  /// Nula quando o firmware não sabe a autonomia.
  int? get autonomiaMinutos =>
      autonomiaBruta == autonomiaDesconhecida ? null : autonomiaBruta;

  /// Lança [FormatException] se o tamanho, a versão ou a carga forem
  /// inválidos.
  static EstadoBateria decodificar(Uint8List dados) {
    if (dados.length != tamanho) {
      throw FormatException(
        'Tamanho de bateria inválido: ${dados.length}, esperado $tamanho',
      );
    }

    final leitura = ByteData.sublistView(dados);

    final versao = leitura.getUint8(0);
    if (versao != versaoSuportada) {
      throw FormatException('Versão de bateria não suportada: $versao');
    }

    final carga = leitura.getUint8(8);
    if (carga > 100 && carga != cargaDesconhecida) {
      throw FormatException('Carga de bateria inválida: $carga');
    }

    return EstadoBateria(
      versao: versao,
      flags: leitura.getUint8(1),
      tensaoMv: leitura.getUint16(2, Endian.little),
      correnteDmA: leitura.getInt16(4, Endian.little),
      potenciaMw: leitura.getUint16(6, Endian.little),
      cargaBruta: carga,
      autonomiaBruta: leitura.getUint16(9, Endian.little),
      consumidoMah: leitura.getUint16(11, Endian.little),
    );
  }
}
