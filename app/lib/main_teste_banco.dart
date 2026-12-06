import 'package:flutter/material.dart';

import 'funcionalidades/medicao/aplicacao/gerenciador_equipamento.dart';
import 'funcionalidades/medicao/aplicacao/resumo_sessao.dart';
import 'funcionalidades/medicao/dominio/exercicio.dart';
import 'funcionalidades/medicao/dominio/sessao_medicao.dart';
import 'main.dart' show AplicativoSamba;
import 'nucleo/aquisicao/fonte_forca_simulada.dart';
import 'nucleo/autenticacao/servico_autenticacao.dart';
import 'nucleo/ble/conexao_equipamento_bluetooth.dart';
import 'nucleo/persistencia/banco_local.dart';
import 'tela_grafico_sessao.dart';
import 'nucleo/aquisicao/series_simuladas.dart';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'nucleo/sincronizacao/teste_supabase.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  const supabaseUrl = String.fromEnvironment('SUPABASE_URL');

  const supabaseKey = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');

  if (supabaseUrl.isEmpty || supabaseKey.isEmpty) {
    throw StateError('Configuração do Supabase ausente.');
  }

  debugPrint('TESTE: iniciando Supabase');

  await Supabase.initialize(url: supabaseUrl, publishableKey: supabaseKey);

  debugPrint('TESTE: Supabase inicializado');

  runApp(
    AplicativoSamba(
      autenticacao: AutenticacaoSupabase(Supabase.instance.client.auth),
      gerenciador: GerenciadorEquipamento(conector: const ConectorBluetooth()),
      inicioAutenticado: (banco) => TelaTesteBanco(banco: banco),
    ),
  );

  debugPrint('TESTE: runApp chamado');

  WidgetsBinding.instance.addPostFrameCallback((_) {
    debugPrint('TESTE: primeiro quadro concluído');
  });
}

class TelaTesteBanco extends StatefulWidget {
  const TelaTesteBanco({super.key, required this.banco});

  final BancoLocal banco;

  @override
  State<TelaTesteBanco> createState() => _TelaTesteBancoState();
}

class _TelaTesteBancoState extends State<TelaTesteBanco> {
  late final String? _usuarioDaTela = widget.banco.usuarioAtual();
  bool get _contaConfere =>
      _usuarioDaTela != null && _usuarioDaTela == widget.banco.usuarioAtual();

  Future<void> _testarSupabase() async {
    if (_ocupado || !_contaConfere) return;

    setState(() {
      _ocupado = true;
      _mensagem = 'Enviando sessão ao Supabase...';
    });

    try {
      final resposta = await TesteSupabase.enviarUltimaSessao(
        widget.banco,
        Supabase.instance.client,
      );

      if (!mounted || !_contaConfere) return;

      setState(() {
        _mensagem = resposta;
      });
    } catch (erro) {
      if (!mounted) return;

      setState(() {
        _mensagem = 'Erro no Supabase: $erro';
      });
    } finally {
      if (mounted) {
        setState(() {
          _ocupado = false;
        });
      }
    }
  }

  bool _ocupado = false;
  String _mensagem = 'Pronto para iniciar a simulação.';

  List<Map<String, Object?>> _sessoes = [];

  @override
  void initState() {
    super.initState();
    _carregarSessoes();
  }

  Future<void> _carregarSessoes() async {
    if (!_contaConfere) return;
    try {
      final registros = await widget.banco.listarSessoes();
      if (mounted && _contaConfere) setState(() => _sessoes = registros);
    } catch (_) {
      if (mounted) {
        setState(() {
          _sessoes = [];
          _mensagem = 'Não foi possível carregar as sessões.';
        });
      }
    }
  }

  Future<void> _executarTeste() async {
    if (_ocupado || !_contaConfere) return;

    setState(() {
      _ocupado = true;
      _mensagem = 'Coletando simulação completa a 1.000 Hz...';
    });

    // Gera a série completa de 10 repetições.
    final serieCompleta = gerarSerieIsometria();

    // Identifica automaticamente a quantidade de amostras.
    final quantidadeEsperada = serieCompleta.length;

    // Utiliza a fonte simulada original do SAMBA.
    final fonte = FonteForcaSimulada(forcasN: serieCompleta);

    try {
      final usuario = widget.banco.exigirUsuario(esperado: _usuarioDaTela);
      // Prepara a escuta antes de iniciar o simulador.
      final coleta = fonte.amostras
          .take(quantidadeEsperada)
          .toList()
          .timeout(const Duration(minutes: 3));

      final inicioUtc = DateTime.now().toUtc();

      final cronometroColeta = Stopwatch()..start();

      await fonte.iniciar();

      // Aguarda o recebimento de todas as amostras da série.
      final amostras = await coleta;

      cronometroColeta.stop();

      await fonte.parar();

      if (!mounted || !_contaConfere) return;
      final sessao = SessaoMedicao(
        exercicio: Exercicio.remada,
        inicio: inicioUtc,
      );
      for (final amostra in amostras) {
        sessao.adicionarAmostra(amostra);
      }
      final destaque = destaqueDoResumo(resumirSessao(sessao));

      // Mede o tempo da gravação no SQLite.
      final cronometro = Stopwatch()..start();
      final sessaoId = await widget.banco.salvarSessao(
        usuarioDaMedicao: usuario,
        exercicio: 'remada',
        inicioUtc: inicioUtc,
        frequenciaHz: 1000,
        amostras: amostras,
        destaque: destaque,
      );

      cronometro.stop();

      // Verifica quantas amostras foram realmente salvas.
      final quantidadeSalva = await widget.banco.contarAmostras(sessaoId);

      await _carregarSessoes();

      if (!mounted || !_contaConfere) return;

      setState(() {
        _mensagem =
            'Recebidas: ${amostras.length}\n'
            'Salvas no SQLite: $quantidadeSalva\n'
            'Tempo de coleta: '
            '${cronometroColeta.elapsedMilliseconds} ms\n'
            'Tempo de gravação: '
            '${cronometro.elapsedMilliseconds} ms';
      });
    } catch (erro) {
      if (!mounted) return;

      setState(() {
        _mensagem = 'Erro durante o teste: $erro';
      });
    } finally {
      await fonte.parar();

      if (mounted) {
        setState(() {
          _ocupado = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final sessoes = _contaConfere ? _sessoes : const <Map<String, Object?>>[];
    return Scaffold(
      appBar: AppBar(title: const Text('SAMBA - Teste SQLite')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: _ocupado ? null : _testarSupabase,
              child: const Text('Testar envio ao Supabase'),
            ),
            const Text(
              'Simulação de força - 1000 Hz',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),

            const SizedBox(height: 16),

            FilledButton(
              onPressed: _ocupado ? null : _executarTeste,
              child: Text(
                _ocupado ? 'Executando teste...' : 'Iniciar simulação',
              ),
            ),

            const SizedBox(height: 16),

            Text(_mensagem),

            const Divider(height: 32),

            Text(
              'Sessões salvas: ${sessoes.length}',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),

            const SizedBox(height: 8),

            Expanded(
              child: ListView.builder(
                itemCount: sessoes.length,
                itemBuilder: (context, index) {
                  final sessao = sessoes[index];

                  return Card(
                    child: ListTile(
                      title: Text('Exercício: ${sessao['exercicio']}'),
                      subtitle: Text(
                        'Amostras: ${sessao['total_amostras']}\n'
                        'Frequência: ${sessao['frequencia_hz']} Hz',
                      ),
                      isThreeLine: true,

                      onTap: () {
                        if (!_contaConfere) return;
                        final id = sessao['id'] as String;

                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (context) => TelaGraficoSessao(
                              sessaoId: id,
                              banco: widget.banco,
                            ),
                          ),
                        );
                      },
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
