import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import '../../funcionalidades/medicao/aplicacao/csv_sessao.dart';
import '../modelos/amostra_forca.dart';

class AmostrasCompactadas {
  AmostrasCompactadas._(this.bytes, this.total)
    : hash = sha256.convert(bytes).toString();

  static const limiteGzip = 6 * 1024 * 1024;
  static const limiteCsv = 32 * 1024 * 1024;
  static const limiteInteiro = 9007199254740991;

  final Uint8List bytes;
  final int total;
  final String hash;

  factory AmostrasCompactadas.criar(List<Map<String, Object?>> linhas) {
    if (linhas.isEmpty) throw const FormatException('Sessão sem amostras.');
    int? sequencia;
    int? timestamp;
    final amostras = linhas.map((linha) {
      final atual = AmostraForca.deLinha(linha);
      _validar(atual, sequencia, timestamp);
      sequencia = atual.sequencia;
      timestamp = atual.timestampUs;
      return atual;
    });
    final csv = utf8.encode(gerarCsvAmostras(amostras));
    if (csv.length > limiteCsv) {
      throw const FormatException('CSV acima do limite.');
    }
    final bytes = Uint8List.fromList(gzip.encode(csv));
    if (bytes.length > limiteGzip) {
      throw const FormatException('Arquivo acima do limite de sincronização.');
    }
    return AmostrasCompactadas._(bytes, linhas.length);
  }

  static Future<List<AmostraForca>> recuperar(
    Uint8List bytes, {
    required String hash,
    required int tamanho,
    required int total,
  }) async {
    if (bytes.length != tamanho ||
        tamanho > limiteGzip ||
        sha256.convert(bytes).toString() != hash ||
        total <= 0) {
      throw const FormatException('Arquivo divergente do manifesto.');
    }
    final amostras = <AmostraForca>[];
    var tamanhoCsv = 0;
    var cabecalho = true;
    int? sequencia;
    int? timestamp;
    final partes = gzip.decoder.bind(Stream.value(bytes)).map((parte) {
      tamanhoCsv += parte.length;
      if (tamanhoCsv > limiteCsv) {
        throw const FormatException('CSV acima do limite.');
      }
      return parte;
    });
    await for (final linha
        in partes.transform(utf8.decoder).transform(const LineSplitter())) {
      if (cabecalho) {
        if (linha != cabecalhoCsvAmostras) {
          throw const FormatException('Formato CSV desconhecido.');
        }
        cabecalho = false;
        continue;
      }
      final campos = linha.split(',');
      if (campos.length != 4 || amostras.length == total) {
        throw const FormatException('Número de amostras inválido.');
      }
      final amostra = AmostraForca(
        sequencia: int.parse(campos[0]),
        timestampUs: int.parse(campos[1]),
        forcaN: double.parse(campos[2]),
        status: int.parse(campos[3]),
      );
      _validar(amostra, sequencia, timestamp);
      sequencia = amostra.sequencia;
      timestamp = amostra.timestampUs;
      amostras.add(amostra);
    }
    if (amostras.length != total) {
      throw const FormatException('Contagem de amostras divergente.');
    }
    return amostras;
  }

  static void _validar(
    AmostraForca amostra,
    int? anterior,
    int? tempoAnterior,
  ) {
    if (amostra.sequencia < 0 ||
        amostra.sequencia > limiteInteiro ||
        amostra.timestampUs < 0 ||
        amostra.timestampUs > limiteInteiro ||
        amostra.status < 0 ||
        amostra.status > limiteInteiro ||
        !amostra.forcaN.isFinite ||
        (anterior != null && amostra.sequencia <= anterior) ||
        (tempoAnterior != null && amostra.timestampUs <= tempoAnterior)) {
      throw const FormatException(
        'Amostra fora do formato ou da ordem esperada.',
      );
    }
  }
}
