import 'package:flutter/material.dart';

import '../../nucleo/autenticacao/peso_da_conta.dart';
import '../../nucleo/autenticacao/servico_autenticacao.dart';
import '../core/app_colors.dart';
import '../core/formatacao.dart';
import '../core/widgets/samba_botao.dart';
import '../core/widgets/samba_cartao.dart';
import '../core/widgets/samba_pagina.dart';
import 'editar_perfil_view.dart';

/// Mostra os dados da conta atual, relidos a cada construção.
class PerfilView extends StatefulWidget {
  const PerfilView({super.key, required this.autenticacao});

  final ServicoAutenticacao autenticacao;

  @override
  State<PerfilView> createState() => _PerfilViewState();
}

class _PerfilViewState extends State<PerfilView> {
  bool _saindo = false;

  String _medida(double? valor, String unidade) {
    if (valor == null) return 'Não informada';
    return '${formatarNumeroCurto(valor)} $unidade';
  }

  Future<void> _editar() async {
    final salvou = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => EditarPerfilView(autenticacao: widget.autenticacao),
      ),
    );
    if (salvou != true || !mounted) return;
    setState(() {});
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Dados atualizados')));
  }

  Future<void> _sair() async {
    if (_saindo) return;
    setState(() => _saindo = true);
    try {
      await widget.autenticacao.sair();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Não foi possível sair. Tente novamente.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _saindo = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final conta = widget.autenticacao.usuarioAtual;
    final dados = conta?.userMetadata;
    final nome = dados?['nome'];
    final altura = dados?['altura_cm'];
    return SambaPagina(
      cabecalho: const SambaTopo(titulo: 'Perfil do Atleta'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Center(
            child: CircleAvatar(
              radius: 40,
              backgroundColor: AppColors.azulEscuro,
              child: Icon(Icons.person, size: 48, color: AppColors.verdeLimao),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            nome is String ? nome : 'Atleta SAMBA',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppColors.azulEscuro,
              fontSize: 22,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 28),
          _CampoPerfil(
            rotulo: 'E-mail',
            valor: conta?.email ?? 'E-mail indisponível',
          ),
          const SizedBox(height: 12),
          _CampoPerfil(
            rotulo: 'Altura',
            valor: _medida(
              altura is num && altura.isFinite ? altura.toDouble() : null,
              'cm',
            ),
          ),
          const SizedBox(height: 12),
          _CampoPerfil(
            rotulo: 'Massa Corporal',
            valor: _medida(pesoDaConta(dados), 'kg'),
          ),
          const Spacer(),
          SambaBotao(
            rotulo: 'Editar dados',
            onPressed: _saindo ? null : _editar,
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 52,
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.erro,
                side: const BorderSide(color: AppColors.erro, width: 1.5),
                shape: const StadiumBorder(),
              ),
              onPressed: _saindo ? null : _sair,
              child: Text(
                _saindo ? 'Saindo...' : 'Sair da Conta',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CampoPerfil extends StatelessWidget {
  const _CampoPerfil({required this.rotulo, required this.valor});

  final String rotulo;
  final String valor;

  @override
  Widget build(BuildContext context) {
    return SambaCartao(
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            rotulo,
            style: const TextStyle(
              color: AppColors.cinza,
              fontWeight: FontWeight.w500,
            ),
          ),
          Flexible(
            child: Text(
              valor,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppColors.azulEscuro,
                fontWeight: FontWeight.bold,
                fontSize: 16,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
