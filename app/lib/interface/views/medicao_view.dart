import 'dart:async';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../funcionalidades/medicao/aplicacao/controlador_medicao.dart';
import '../../funcionalidades/medicao/aplicacao/curva_ao_vivo.dart';
import '../../funcionalidades/medicao/aplicacao/gerenciador_equipamento.dart';
import '../../funcionalidades/medicao/dominio/exercicio.dart';
import '../../funcionalidades/medicao/dominio/sessao_medicao.dart';

import '../core/app_colors.dart';
import '../core/estado_alvo.dart';
import '../core/mensagens_erro.dart';
import '../core/tela_ligada.dart';

import '../core/widgets/cartao_alvo.dart';
import '../core/widgets/dialogo_alvo.dart';
import '../core/widgets/grafico_forca_ao_vivo.dart';
import '../core/widgets/samba_botao.dart';
import '../core/widgets/samba_metrica.dart';
import '../core/widgets/samba_pagina.dart';
import '../core/widgets/status_conexao.dart';

class MedicaoView extends StatefulWidget {
  const MedicaoView({
    super.key,
    required this.gerenciador,
    required this.usuarioAtual,
  });

  /// De onde vem a fonte de força de cada medição: o equipamento conectado
  /// ou, no modo simulado, uma série gerada.
  final GerenciadorEquipamento gerenciador;
  final String? Function() usuarioAtual;

  @override
  State<MedicaoView> createState() => _MedicaoViewState();
}

class _MedicaoViewState extends State<MedicaoView> {
  Timer? _timer;
  ControladorMedicao? _controlador;
  CurvaAoVivo? _curva;
  List<FlSpot> _pontos = const [];
  double? _alvoN;
  Exercicio? _exercicio;
  String? _usuarioDaMedicao;

  /// Esperando o equipamento confirmar o início da aquisição.
  bool _iniciando = false;
  bool _finalizando = false;

  /// A conexão caiu ou o equipamento reiniciou no meio da medição.
  bool _interrompida = false;
  bool _semCalibracao = false;

  /// Mensagem de uma medição que não chegou a começar.
  String? _erroInicio;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_exercicio != null) return;
    _exercicio = ModalRoute.of(context)!.settings.arguments as Exercicio;
    unawaited(_iniciarMedicao());
  }

  @override
  void dispose() {
    _descartarControlador();
    super.dispose();
  }

  /// Cria o controlador com a fonte do gerenciador e espera o equipamento
  /// confirmar o início. Qualquer falha vira [_erroInicio], com a tela
  /// oferecendo tentar de novo.
  Future<void> _iniciarMedicao() async {
    final usuario = widget.usuarioAtual();
    if (usuario == null ||
        usuario.isEmpty ||
        (_usuarioDaMedicao != null && _usuarioDaMedicao != usuario)) {
      setState(() => _erroInicio = 'Entre na sua conta para medir.');
      return;
    }
    _usuarioDaMedicao = usuario;
    final exercicio = _exercicio!;
    final gerenciador = widget.gerenciador;
    _iniciando = true;
    _erroInicio = null;
    _interrompida = false;
    _semCalibracao =
        gerenciador.modo == ModoAquisicao.bluetooth &&
        (gerenciador.ultimoEstado?.semCalibracao ?? false);
    unawaited(TelaLigada.manter());

    ControladorMedicao? controlador;
    try {
      controlador = ControladorMedicao(
        fonte: gerenciador.criarFonte(exercicio),
      );
      controlador.addListener(_aoMudarControlador);
      _controlador = controlador;
      // A sessão existe logo na primeira linha de iniciar, antes da espera.
      final inicio = controlador.iniciar(exercicio);
      _curva = CurvaAoVivo(sessao: controlador.sessao!);
      _iniciarTimer();
      await inicio;
      if (!mounted || !identical(_controlador, controlador)) return;
      setState(() => _iniciando = false);
    } catch (erro) {
      if (!mounted || !identical(_controlador, controlador)) return;
      if (controlador != null && controlador.interrompida) {
        // O equipamento caiu durante o início; a interrupção já foi tratada.
        setState(() => _iniciando = false);
        return;
      }
      _descartarControlador();
      setState(() {
        _iniciando = false;
        _erroInicio = descreverErro(erro);
      });
    }
  }

  void _iniciarTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(milliseconds: 200), (timer) {
      if (!mounted || _curva == null) return;
      setState(_atualizarPontos);
    });
  }

  void _atualizarPontos() {
    final curva = _curva;
    if (curva == null) return;
    _pontos = [
      for (final ponto in curva.atualizar()) FlSpot(ponto.tempoS, ponto.forcaN),
    ];
  }

  /// Chamado a cada mudança do controlador; só interessa a interrupção, que
  /// aparece na tela assim que acontece, sem esperar o toque no botão.
  void _aoMudarControlador() {
    final controlador = _controlador;
    if (!mounted ||
        controlador == null ||
        !controlador.interrompida ||
        _interrompida ||
        _finalizando) {
      return;
    }
    _timer?.cancel();
    unawaited(TelaLigada.liberar());
    setState(() {
      _interrompida = true;
      _atualizarPontos();
    });
  }

  void _descartarControlador() {
    _timer?.cancel();
    _timer = null;
    final controlador = _controlador;
    _controlador = null;
    _curva = null;
    controlador?.removeListener(_aoMudarControlador);
    controlador?.dispose();
    unawaited(TelaLigada.liberar());
  }

  /// Descarta a medição atual, se houver, e começa outra.
  void _medirDeNovo() {
    _descartarControlador();
    setState(() {
      _pontos = const [];
      _finalizando = false;
    });
    unawaited(_iniciarMedicao());
  }

  Future<void> _finalizar() async {
    final controlador = _controlador;
    if (controlador == null || _finalizando || _iniciando) return;
    setState(() => _finalizando = true);
    _timer?.cancel();

    // Se a parada falhar, a sessão sai finalizada mesmo assim e o resultado
    // é mostrado normalmente, com o aviso.
    SessaoMedicao? sessao;
    String? avisoFinalizacao;
    try {
      sessao = await controlador.finalizar();
    } catch (erro) {
      sessao = controlador.sessao;
      avisoFinalizacao = descreverErro(erro);
    }
    unawaited(TelaLigada.liberar());
    if (!mounted) return;
    if (_usuarioDaMedicao == null ||
        widget.usuarioAtual() != _usuarioDaMedicao) {
      Navigator.of(context).maybePop();
      return;
    }

    if (sessao == null || !sessao.finalizada) {
      setState(() => _finalizando = false);
      _iniciarTimer();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Não foi possível finalizar a medição. ${avisoFinalizacao ?? ''}',
          ),
        ),
      );
      return;
    }

    Navigator.pushReplacementNamed(
      context,
      '/resultado',
      arguments: {
        'sessao': sessao,
        'usuarioDaSessao': _usuarioDaMedicao,
        'forcaAlvoN': _alvoN,
        'amostrasSaturadas': controlador.amostrasSaturadas,
        'amostrasComErroAdc': controlador.amostrasComErroAdc,
        'semCalibracao': _semCalibracao,
        'motivoInterrupcao': controlador.motivoInterrupcao,
        'avisoFinalizacao': avisoFinalizacao,
      },
    );
  }

  Future<void> _definirAlvo() async {
    final resposta = await showDialog<RespostaAlvo>(
      context: context,
      builder: (dialogContext) => Theme(
        data: Theme.of(dialogContext).copyWith(
          colorScheme: const ColorScheme.light(
            primary: AppColors.azulEscuro,
            onPrimary: AppColors.branco,
            surface: AppColors.branco,
            onSurface: AppColors.azulEscuro,
          ),
          dialogTheme: DialogThemeData(
            backgroundColor: AppColors.branco,
            titleTextStyle: const TextStyle(
              color: AppColors.azulEscuro,
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
              side: const BorderSide(color: AppColors.azulEscuro, width: 1.5),
            ),
          ),
        ),
        child: Builder(
          builder: (themedContext) {
            // Dispara o diálogo original já herdando o tema claro de alto contraste
            Future.microtask(() async {
              if (!themedContext.mounted) return;
              final res = await mostrarDialogoAlvo(
                themedContext,
                alvoAtual: _alvoN,
              );
              if (themedContext.mounted) Navigator.pop(themedContext, res);
            });
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    if (resposta == null || !mounted) return;
    setState(() => _alvoN = resposta.valorN);
  }

  String _formatarTempo(int segundosTotal) {
    final minutos = (segundosTotal ~/ 60).toString().padLeft(2, '0');
    final segs = (segundosTotal % 60).toString().padLeft(2, '0');
    return '$minutos:$segs';
  }

  @override
  Widget build(BuildContext context) {
    final erro = _erroInicio;
    return SambaPagina(
      cabecalho: SambaTopo(
        titulo: erro != null
            ? 'Medição'
            : _interrompida
            ? 'Medição Interrompida'
            : 'Medição em Andamento',
        mostrarVoltar: false,
      ),
      espacamentoSuperior: 24,
      redimensionarComTeclado: false,
      rolavel: false,
      child: erro != null ? _buildErroInicio(erro) : _buildMedicao(),
    );
  }

  Widget _buildMedicao() {
    final forcaAtual = _pontos.isEmpty ? null : _pontos.last.y;
    final alvo = _alvoN;
    final estadoAlvo = estadoDoAlvo(forcaAtual, alvo);
    final percentual = (forcaAtual != null && alvo != null)
        ? '${(forcaAtual / alvo * 100).round()}%'
        : '—';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: GraficoForcaAoVivo(
            pontos: _pontos,
            alvoN: alvo,
            estadoAlvo: estadoAlvo,
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: SambaMetrica(
                titulo: 'Tempo',
                valor: _formatarTempo(
                  (_controlador?.sessao?.duracaoDadosS ?? 0).floor(),
                ),
                compacto: true,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: SambaMetrica(
                titulo: 'Força atual',
                valor: forcaAtual == null ? '—' : '${forcaAtual.round()} N',
                compacto: true,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: SambaMetrica(
                titulo: '% do alvo',
                valor: percentual,
                compacto: true,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (_interrompida)
          ..._buildInterrupcao()
        else ...[
          CartaoAlvo(alvoN: alvo, forcaN: forcaAtual, onTap: _definirAlvo),
          const SizedBox(height: 10),
          Text(
            _iniciando
                ? 'Iniciando aquisição...'
                : '${_controlador?.sessao?.quantidadeAmostras ?? 0} '
                      'amostras recebidas',
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.cinza, fontSize: 14),
          ),
          const SizedBox(height: 16),
          SambaBotao(
            rotulo: 'Finalizar Medição',
            rotuloCarregando: 'Finalizando...',
            carregando: _finalizando,
            onPressed: _iniciando ? null : _finalizar,
          ),
        ],
      ],
    );
  }

  /// Motivo da interrupção e as duas saídas: ver o que foi medido até ali ou
  /// medir de novo.
  List<Widget> _buildInterrupcao() {
    final motivo = _controlador?.motivoInterrupcao ?? '';
    return [
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFFFDECEA),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppColors.erro, width: 1.5),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.warning_amber_rounded, color: AppColors.erro),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Medição interrompida',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: AppColors.erro,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    motivo,
                    style: const TextStyle(
                      fontSize: 14,
                      color: AppColors.azulEscuro,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${_controlador?.sessao?.quantidadeAmostras ?? 0} '
                    'amostras foram guardadas.',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.cinza,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 16),
      SambaBotao(
        rotulo: 'Ver resultado parcial',
        rotuloCarregando: 'Abrindo resultado...',
        carregando: _finalizando,
        onPressed: _finalizar,
      ),
      const SizedBox(height: 10),
      SambaBotaoContorno(
        rotulo: 'Medir novamente',
        onPressed: _finalizando ? null : _medirDeNovo,
      ),
    ];
  }

  Widget _buildErroInicio(String erro) {
    final bluetooth = widget.gerenciador.modo == ModoAquisicao.bluetooth;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: Center(
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.error_outline,
                    size: 48,
                    color: AppColors.erro,
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Não foi possível iniciar a medição',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: AppColors.azulEscuro,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    erro,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 16,
                      color: AppColors.cinza,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        SambaBotao(rotulo: 'Tentar novamente', onPressed: _medirDeNovo),
        if (bluetooth) ...[
          const SizedBox(height: 10),
          SambaBotaoContorno(
            rotulo: 'Conexão do equipamento',
            onPressed: () =>
                mostrarPainelConexao(context, gerenciador: widget.gerenciador),
          ),
        ],
        const SizedBox(height: 4),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text(
            'Voltar',
            style: TextStyle(
              color: AppColors.cinza,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}
