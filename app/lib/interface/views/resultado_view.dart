import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../funcionalidades/medicao/aplicacao/arquivo_csv_sessao.dart';
import '../../funcionalidades/medicao/aplicacao/curva_reduzida.dart';
import '../../funcionalidades/medicao/aplicacao/frequencia_media.dart';
import '../../funcionalidades/medicao/aplicacao/resumo_sessao.dart';

import '../../funcionalidades/medicao/dominio/exercicio.dart';
import '../../funcionalidades/medicao/dominio/sessao_medicao.dart';

import '../../nucleo/modelos/destaque_sessao.dart';
import '../../nucleo/persistencia/banco_local.dart';

import '../core/app_colors.dart';
import '../core/widgets/cartoes_resumo.dart';
import '../core/widgets/grafico_forca_ao_vivo.dart';
import '../core/widgets/samba_botao.dart';
import '../core/widgets/samba_pagina.dart';
import '../core/widgets/avisos_equipamento.dart';

class ResultadoView extends StatefulWidget {
  const ResultadoView({super.key, required this.banco, this.massaCorporalKg});

  final BancoLocal banco;
  final double? massaCorporalKg;

  @override
  State<ResultadoView> createState() => _ResultadoViewState();
}

class _ResultadoViewState extends State<ResultadoView> {
  SessaoMedicao? _sessao;
  String? _usuarioDaSessao;
  double? _forcaAlvoN;
  bool _somenteLeitura = false;

  int _amostrasSaturadas = 0;
  int _amostrasComErroAdc = 0;
  bool _semCalibracao = false;
  String? _motivoInterrupcao;
  String? _avisoFinalizacao;

  List<FlSpot> _pontosCurva = const [];
  ResumoSessao _resumo = const ResumoNaoProcessado('Sem dados.');
  DestaqueSessao? _destaque;
  bool _inicializado = false;
  bool _salvando = false;
  bool _exportando = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_inicializado) return;
    _inicializado = true;

    final args = ModalRoute.of(context)?.settings.arguments;
    SessaoMedicao? sessao;

    if (args is Map<String, dynamic>) {
      sessao = args['sessao'] as SessaoMedicao?;
      _usuarioDaSessao = args['usuarioDaSessao'] as String?;
      _forcaAlvoN = args['forcaAlvoN'] as double?;
      _somenteLeitura = args['somenteLeitura'] == true;
      if (_somenteLeitura) _destaque = args['destaque'] as DestaqueSessao?;
      _amostrasSaturadas = args['amostrasSaturadas'] as int? ?? 0;
      _amostrasComErroAdc = args['amostrasComErroAdc'] as int? ?? 0;
      _semCalibracao = args['semCalibracao'] == true;
      _motivoInterrupcao = args['motivoInterrupcao'] as String?;
      _avisoFinalizacao = args['avisoFinalizacao'] as String?;
    }

    if (sessao == null || !_contaConfere) return;

    _sessao = sessao;
    _pontosCurva = [
      for (final ponto in reduzirCurva(sessao.amostras))
        FlSpot(ponto.tempoS, ponto.forcaN),
    ];
    _resumo = resumirSessao(sessao, massaCorporalKg: widget.massaCorporalKg);
    _destaque ??= destaqueDoResumo(_resumo);
  }

  bool get _contaConfere =>
      _usuarioDaSessao != null &&
      _usuarioDaSessao == widget.banco.usuarioAtual();

  void _conferirConta() {
    if (!mounted || !_contaConfere) {
      throw StateError('A sessão não pertence à conta atual.');
    }
  }

  String _nomeExercicio(Exercicio exercicio) => switch (exercicio) {
    Exercicio.remada => 'Remada',
    Exercicio.extensora => 'Extensora',
    Exercicio.salto => 'Salto Vertical',
    Exercicio.terra => 'Levantamento Terra',
  };

  Future<void> _exportarCsv() async {
    final sessao = _sessao;
    if (sessao == null || _exportando) return;

    setState(() => _exportando = true);
    try {
      await exportarCsvAutorizado(
        sessao: sessao,
        conferirConta: _conferirConta,
        pastaTemporaria: getTemporaryDirectory,
        compartilhar: (caminho) async {
          await SharePlus.instance.share(
            ShareParams(
              files: [XFile(caminho, mimeType: 'text/csv')],
              text: 'Dados brutos - SAMBA',
            ),
          );
        },
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Não foi possível exportar o CSV.')),
      );
    } finally {
      if (mounted) setState(() => _exportando = false);
    }
  }

  Future<void> _salvar() async {
    final sessao = _sessao;
    if (sessao == null || _salvando || _somenteLeitura) return;

    setState(() => _salvando = true);
    final amostras = sessao.amostras;
    try {
      _conferirConta();
      await widget.banco.salvarSessao(
        usuarioDaMedicao: _usuarioDaSessao!,
        exercicio: sessao.exercicio.name,
        inicioUtc: sessao.inicio,
        frequenciaHz: frequenciaMediaHz(amostras),
        amostras: amostras,
        destaque: _destaque!,
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _salvando = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Não foi possível salvar o treino.')),
      );
      return;
    }

    if (!mounted || !_contaConfere) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Treino salvo com sucesso!')));
    Navigator.pushNamedAndRemoveUntil(context, '/home', (route) => false);
  }

  Future<void> _confirmarDescarte() async {
    if (_salvando || _exportando) return;

    final descartar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.branco,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: const BorderSide(color: AppColors.azulEscuro, width: 1.5),
        ),
        title: const Text(
          'Descartar treino?',
          style: TextStyle(
            color: AppColors.azulEscuro,
            fontWeight: FontWeight.bold,
          ),
        ),
        content: const Text(
          'Os dados desta medição serão perdidos permanentemente.',
          style: TextStyle(color: AppColors.azulEscuro, fontSize: 15),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text(
              'Cancelar',
              style: TextStyle(
                color: AppColors.azulEscuro,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.erro,
              foregroundColor: AppColors.branco,
              shape: const StadiumBorder(),
            ),
            child: const Text(
              'Descartar',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );

    if (descartar == true && mounted) {
      Navigator.pushNamedAndRemoveUntil(context, '/home', (route) => false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sessao = _contaConfere ? _sessao : null;

    return PopScope(
      canPop: _somenteLeitura,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_somenteLeitura) _confirmarDescarte();
      },
      child: SambaPagina(
        cabecalho: SambaTopo(
          titulo: _somenteLeitura ? 'Detalhes do Treino' : 'Análise Pós-Treino',
          mostrarVoltar: _somenteLeitura,
        ),
        rolavel: false,
        child: sessao == null
            ? _buildSemDados()
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildInfoSessao(sessao),
                  const SizedBox(height: 12),
                  GraficoForcaResultado(
                    pontos: _pontosCurva,
                    alvoN: _forcaAlvoN,
                  ),
                  const SizedBox(height: 16),
                  Expanded(
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          AvisosResultado(
                            amostrasSaturadas: _amostrasSaturadas,
                            amostrasComErroAdc: _amostrasComErroAdc,
                            semCalibracao: _semCalibracao,
                            motivoInterrupcao: _motivoInterrupcao,
                            avisoFinalizacao: _avisoFinalizacao,
                          ),
                          CartoesResumo(
                            resumo: _resumo,
                            destaque: formatarDestaque(_destaque),
                          ),
                          if (_resumo is ResumoSalto) ...[
                            const SizedBox(height: 12),
                            const Text(
                              'Medidas pelo tempo de voo.',
                              style: TextStyle(
                                fontSize: 13,
                                color: AppColors.cinza,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SambaBotaoContorno(
                    rotulo: _exportando ? 'Exportando CSV...' : 'Exportar CSV',
                    onPressed: (_salvando || _exportando) ? null : _exportarCsv,
                  ),
                  if (!_somenteLeitura) ...[
                    const SizedBox(height: 10),
                    SambaBotao(
                      rotulo: 'Salvar Treino',
                      rotuloCarregando: 'Salvando...',
                      carregando: _salvando,
                      onPressed: _exportando ? null : _salvar,
                    ),
                    const SizedBox(height: 4),
                    TextButton(
                      onPressed: (_salvando || _exportando)
                          ? null
                          : _confirmarDescarte,
                      child: const Text(
                        'Descartar treino',
                        style: TextStyle(
                          color: AppColors.cinza,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
      ),
    );
  }

  Widget _buildInfoSessao(SessaoMedicao sessao) {
    final duracao = (sessao.duracaoDadosS?.toStringAsFixed(1) ?? '0,0')
        .replaceAll('.', ',');
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          _nomeExercicio(sessao.exercicio),
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: AppColors.azulEscuro,
          ),
        ),
        Text(
          '$duracao s · ${sessao.quantidadeAmostras} amostras',
          style: const TextStyle(
            fontSize: 13,
            color: AppColors.cinza,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }

  Widget _buildSemDados() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Text(
          'Nenhuma sessão encontrada para exibir.',
          style: TextStyle(color: AppColors.cinza, fontSize: 16),
        ),
        const SizedBox(height: 20),
        SambaBotao(
          rotulo: 'Voltar',
          onPressed: () {
            if (_somenteLeitura && Navigator.canPop(context)) {
              Navigator.pop(context);
            } else {
              Navigator.pushNamedAndRemoveUntil(context, '/home', (_) => false);
            }
          },
        ),
      ],
    );
  }
}
