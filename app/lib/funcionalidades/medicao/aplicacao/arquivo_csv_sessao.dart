import 'dart:io';
import 'dart:isolate';

import 'package:path/path.dart' as caminho;

import '../dominio/sessao_medicao.dart';
import 'csv_sessao.dart';

/// Gera o CSV fora da linha principal e o grava em [pasta], que deve existir,
/// como `samba_<exercicio>_<aaaa-mm-dd>_<hh-mm-ss>.csv`; devolve o caminho.
Future<String> gravarCsvSessao(SessaoMedicao sessao, Directory pasta) async {
  final csv = await Isolate.run(() => gerarCsvSessao(sessao));
  final arquivo = File(caminho.join(pasta.path, _nomeArquivo(sessao)));
  await arquivo.writeAsString(csv);
  return arquivo.path;
}

String _nomeArquivo(SessaoMedicao sessao) {
  final inicio = sessao.inicio;
  String digitos(int valor, [int quantidade = 2]) =>
      valor.toString().padLeft(quantidade, '0');
  final data =
      '${digitos(inicio.year, 4)}-${digitos(inicio.month)}-'
      '${digitos(inicio.day)}';
  final hora =
      '${digitos(inicio.hour)}-${digitos(inicio.minute)}-'
      '${digitos(inicio.second)}';
  return 'samba_${sessao.exercicio.name}_${data}_$hora.csv';
}
