import 'package:flutter/material.dart';

import '../../funcionalidades/historico/aplicacao/historico_sessoes.dart';
import '../../funcionalidades/medicao/aplicacao/resumo_sessao.dart';
import '../../funcionalidades/medicao/dominio/sessao_medicao.dart';
import '../../nucleo/sincronizacao/servico_sincronizacao.dart';
import '../core/app_colors.dart';
import '../core/rotulos.dart';
import '../core/widgets/samba_botao.dart';
import '../core/widgets/samba_cartao.dart';
import '../core/widgets/samba_pagina.dart';

class HistoricoView extends StatefulWidget {
  const HistoricoView({
    super.key,
    required this.carregar,
    required this.abrirSessao,
    required this.usuarioAtual,
    this.sincronizacao,
  });

  final Future<List<ItemHistorico>> Function() carregar;
  final Future<SessaoMedicao> Function(String id) abrirSessao;
  final String? Function() usuarioAtual;
  final ServicoSincronizacao? sincronizacao;

  @override
  State<HistoricoView> createState() => _HistoricoViewState();
}

class _HistoricoViewState extends State<HistoricoView> {
  late Future<List<ItemHistorico>> _itens;
  late final String? _usuario = widget.usuarioAtual();
  bool _abrindo = false;
  bool _sincronizando = false;
  final _estados = <String, EstadoSincronizacao>{};

  Future<void> _sincronizar() async {
    if (_sincronizando ||
        _usuario == null ||
        widget.usuarioAtual() != _usuario) {
      return;
    }
    setState(() {
      _sincronizando = true;
      _estados.clear();
    });
    const falha =
        'Verifique a conexão e tente novamente. Os treinos locais continuam salvos.';
    var mensagem = falha;
    try {
      final resultado = await widget.sincronizacao!.sincronizar(
        aoMudar: (id, estado) {
          if (mounted && widget.usuarioAtual() == _usuario) {
            setState(() => _estados[id] = estado);
          }
        },
      );
      mensagem =
          '${resultado.enviados} enviados, ${resultado.recuperados} recuperados.';
      if (resultado.falhas > 0) {
        mensagem += ' ${resultado.falhas} falhas. $falha';
      }
    } catch (_) {
      // Os treinos permanecem no SQLite para nova tentativa.
    } finally {
      if (mounted && widget.usuarioAtual() == _usuario) {
        _sincronizando = false;
        _recarregar();
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(mensagem)));
      }
    }
  }

  @override
  void initState() {
    super.initState();
    _itens = _carregar();
  }

  Future<List<ItemHistorico>> _carregar() async {
    if (_usuario == null || widget.usuarioAtual() != _usuario) return [];
    return widget.carregar();
  }

  void _recarregar() {
    setState(() {
      _itens = _carregar();
    });
  }

  Future<void> _abrir(ItemHistorico item) async {
    if (_abrindo || _usuario == null || widget.usuarioAtual() != _usuario) {
      return;
    }
    _abrindo = true;
    try {
      final sessao = await widget.abrirSessao(item.id);
      if (!mounted || widget.usuarioAtual() != _usuario) return;
      await Navigator.pushNamed(
        context,
        '/resultado',
        arguments: {
          'sessao': sessao,
          'usuarioDaSessao': _usuario,
          'somenteLeitura': true,
          'destaque': item.destaque,
        },
      );
      if (item.destaque == null &&
          mounted &&
          widget.usuarioAtual() == _usuario) {
        _recarregar();
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Não foi possível abrir este treino.')),
      );
    } finally {
      _abrindo = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final lista = FutureBuilder<List<ItemHistorico>>(
      future: _itens,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(
            child: CircularProgressIndicator(color: AppColors.azulEscuro),
          );
        }
        if (snapshot.hasError) {
          return _MensagemCentral(
            icone: Icons.error_outline,
            titulo: 'Não foi possível carregar os treinos',
            acao: SambaBotaoContorno(
              rotulo: 'Tentar novamente',
              onPressed: _recarregar,
            ),
          );
        }
        final itens = _usuario != null && widget.usuarioAtual() == _usuario
            ? snapshot.data ?? const <ItemHistorico>[]
            : const <ItemHistorico>[];
        if (itens.isEmpty) {
          return const _MensagemCentral(
            icone: Icons.folder_open,
            titulo: 'Nenhum treino salvo ainda',
            descricao: 'Os treinos salvos aparecem aqui.',
          );
        }
        return ListView.separated(
          padding: EdgeInsets.zero,
          itemCount: itens.length,
          separatorBuilder: (context, index) => const SizedBox(height: 12),
          itemBuilder: (context, index) => _CartaoTreino(
            item: itens[index],
            onTap: () => _abrir(itens[index]),
            estado: widget.sincronizacao == null
                ? null
                : switch (_estados[itens[index].id]) {
                    EstadoSincronizacao.sincronizando => 'Sincronizando',
                    EstadoSincronizacao.falha => 'Falha na sincronização',
                    EstadoSincronizacao.sincronizado => 'Sincronizado',
                    null =>
                      itens[index].sincronizado
                          ? 'Sincronizado'
                          : 'Aguardando sincronização',
                  },
          ),
        );
      },
    );
    return SambaPagina(
      cabecalho: const SambaTopo(titulo: 'Histórico de Treinos'),
      rolavel: false,
      child: widget.sincronizacao == null
          ? lista
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SambaBotaoContorno(
                  rotulo: _sincronizando
                      ? 'Sincronizando…'
                      : 'Sincronizar agora',
                  onPressed: _sincronizando ? null : _sincronizar,
                ),
                const SizedBox(height: 12),
                Expanded(child: lista),
              ],
            ),
    );
  }
}

class _CartaoTreino extends StatelessWidget {
  const _CartaoTreino({required this.item, required this.onTap, this.estado});

  final ItemHistorico item;
  final VoidCallback onTap;
  final String? estado;

  @override
  Widget build(BuildContext context) {
    return SambaCartao(
      onTap: onTap,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  rotuloExercicio(item.exercicio),
                  style: const TextStyle(
                    color: AppColors.azulEscuro,
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  formatarDataHistorico(item.inicio),
                  style: const TextStyle(color: AppColors.cinza, fontSize: 12),
                ),
                if (estado != null)
                  Text(
                    estado!,
                    style: const TextStyle(
                      color: AppColors.cinza,
                      fontSize: 12,
                    ),
                  ),
              ],
            ),
          ),
          Text(
            formatarDestaque(item.destaque),
            style: const TextStyle(
              color: AppColors.azulEscuro,
              fontWeight: FontWeight.bold,
              fontSize: 18,
            ),
          ),
        ],
      ),
    );
  }
}

class _MensagemCentral extends StatelessWidget {
  const _MensagemCentral({
    required this.icone,
    required this.titulo,
    this.descricao,
    this.acao,
  });

  final IconData icone;
  final String titulo;
  final String? descricao;
  final Widget? acao;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icone, size: 48, color: AppColors.cinza),
          const SizedBox(height: 12),
          Text(
            titulo,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppColors.azulEscuro,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          if (descricao != null) ...[
            const SizedBox(height: 6),
            Text(
              descricao!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.cinza, fontSize: 14),
            ),
          ],
          if (acao != null) ...[const SizedBox(height: 20), acao!],
        ],
      ),
    );
  }
}
