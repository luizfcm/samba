import 'package:flutter/material.dart';

import '../../funcionalidades/perfil/aplicacao/perfil_atleta.dart';
import '../core/app_colors.dart';
import '../core/formatacao.dart';
import '../core/widgets/samba_botao.dart';
import '../core/widgets/samba_cartao.dart';
import '../core/widgets/samba_pagina.dart';
import 'editar_perfil_view.dart';

class PerfilView extends StatelessWidget {
  const PerfilView({super.key, required this.perfil});

  final PerfilAtleta perfil;

  void _sair(BuildContext context) {
    Navigator.pushNamedAndRemoveUntil(context, '/login', (route) => false);
  }

  Future<void> _editar(BuildContext context) async {
    final salvou = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => EditarPerfilView(perfil: perfil)),
    );
    if (salvou == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Dados atualizados')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: perfil,
      builder: (context, _) => _pagina(context, perfil.dados),
    );
  }

  Widget _pagina(BuildContext context, DadosAtleta dados) {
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
            dados.nome,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppColors.azulEscuro,
              fontSize: 22,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 28),
          _CampoPerfil(rotulo: 'E-mail', valor: dados.email),
          const SizedBox(height: 12),
          _CampoPerfil(
            rotulo: 'Altura',
            valor: '${formatarNumeroCurto(dados.alturaCm)} cm',
          ),
          const SizedBox(height: 12),
          _CampoPerfil(
            rotulo: 'Massa Corporal',
            valor: '${formatarNumeroCurto(dados.pesoKg)} kg',
          ),
          const Spacer(),
          SambaBotao(
            rotulo: 'Editar dados',
            onPressed: () => _editar(context),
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
              onPressed: () => _sair(context),
              child: const Text(
                'Sair da Conta',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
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
