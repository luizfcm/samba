import '../../../nucleo/modelos/amostra_forca.dart';
import '../../../nucleo/modelos/destaque_sessao.dart';
import '../../../nucleo/persistencia/banco_local.dart';
import '../../medicao/aplicacao/resumo_sessao.dart';
import '../../medicao/dominio/exercicio.dart';
import '../../medicao/dominio/sessao_medicao.dart';

class ItemHistorico {
  const ItemHistorico({
    required this.id,
    required this.exercicio,
    required this.inicio,
    required this.destaque,
    this.sincronizado = false,
  });

  final String id;
  final Exercicio exercicio;
  final DateTime inicio;
  final DestaqueSessao? destaque;
  final bool sincronizado;

  factory ItemHistorico.deLinha(Map<String, Object?> linha) {
    final nome = linha['exercicio'] as String?;
    final exercicio = Exercicio.values.firstWhere(
      (e) => e.name == nome,
      orElse: () => Exercicio.remada,
    );
    final inicio =
        DateTime.tryParse(linha['inicio_utc'] as String? ?? '')?.toLocal() ??
        DateTime.fromMillisecondsSinceEpoch(0);
    return ItemHistorico(
      id: linha['id'] as String,
      exercicio: exercicio,
      inicio: inicio,
      destaque: DestaqueSessao.deLinha(linha),
      sincronizado: linha['sincronizado'] == 1,
    );
  }
}

Future<List<ItemHistorico>> listarHistorico(BancoLocal banco) async {
  final linhas = await banco.listarSessoes();
  return [for (final linha in linhas) ItemHistorico.deLinha(linha)];
}

Future<SessaoMedicao> carregarSessao(BancoLocal banco, String id) async {
  final usuario = banco.exigirUsuario();
  final registro = await banco.buscarSessao(id);
  banco.exigirUsuario(esperado: usuario);
  if (registro == null) throw StateError('Sessão não encontrada.');

  final item = ItemHistorico.deLinha(registro);
  final linhas = await banco.listarAmostrasDaSessao(id);
  banco.exigirUsuario(esperado: usuario);

  final sessao = SessaoMedicao(exercicio: item.exercicio, inicio: item.inicio);
  for (final linha in linhas) {
    sessao.adicionarAmostra(
      AmostraForca(
        sequencia: linha['sequencia'] as int,
        timestampUs: linha['timestamp_us'] as int,
        forcaN: (linha['forca_n'] as num).toDouble(),
        status: linha['status'] as int,
      ),
    );
  }

  final amostras = sessao.amostras;
  final duracaoUs = amostras.length < 2
      ? 0
      : amostras.last.timestampUs - amostras.first.timestampUs;
  sessao.finalizar(termino: item.inicio.add(Duration(microseconds: duracaoUs)));
  if (item.destaque == null) {
    await banco.preencherDestaquePendente(
      sessaoId: id,
      usuarioDaSessao: usuario,
      destaque: destaqueDoResumo(resumirSessao(sessao)),
    );
    banco.exigirUsuario(esperado: usuario);
  }
  return sessao;
}
