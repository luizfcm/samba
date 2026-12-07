import '../../../nucleo/modelos/amostra_forca.dart';
import '../dominio/sessao_medicao.dart';

/// Uma linha por amostra, separada por vírgulas, com ponto decimal e quebra de
/// linha `\n`, inclusive depois da última.
const cabecalhoCsvAmostras = 'sequencia,timestamp_us,forca_n,status';

String gerarCsvSessao(SessaoMedicao sessao) =>
    gerarCsvAmostras(sessao.amostrasDesde(0));

String gerarCsvAmostras(Iterable<AmostraForca> amostras) {
  final csv = StringBuffer('$cabecalhoCsvAmostras\n');
  for (final amostra in amostras) {
    csv
      ..write(amostra.sequencia)
      ..write(',')
      ..write(amostra.timestampUs)
      ..write(',')
      ..write(amostra.forcaN)
      ..write(',')
      ..write(amostra.status)
      ..write('\n');
  }
  return csv.toString();
}
