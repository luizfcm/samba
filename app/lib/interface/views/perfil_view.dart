import 'package:flutter/material.dart';

import '../core/app_colors.dart';
import '../core/widgets/samba_cartao.dart';
import '../core/widgets/samba_pagina.dart';

class PerfilView extends StatefulWidget {
  const PerfilView({
    super.key,
    this.nome = 'Atleta SAMBA',
    required this.email,
    required this.aoSair,
    this.alturaCm,
    this.pesoKg,
  });

  final String nome;
  final String email;
  final double? alturaCm;
  final double? pesoKg;
  final Future<void> Function() aoSair;

  @override
  State<PerfilView> createState() => _PerfilViewState();
}

class _PerfilViewState extends State<PerfilView> {
  bool _saindo = false;

  String _medida(double? valor, String unidade) {
    if (valor == null) return 'Não informada';
    final texto = valor == valor.roundToDouble()
        ? valor.round().toString()
        : valor.toStringAsFixed(1).replaceAll('.', ',');
    return '$texto $unidade';
  }

  Future<void> _sair() async {
    if (_saindo) return;
    setState(() => _saindo = true);
    try {
      await widget.aoSair();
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
            widget.nome,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppColors.azulEscuro,
              fontSize: 22,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 28),
          _CampoPerfil(rotulo: 'E-mail', valor: widget.email),
          const SizedBox(height: 12),
          _CampoPerfil(rotulo: 'Altura', valor: _medida(widget.alturaCm, 'cm')),
          const SizedBox(height: 12),
          _CampoPerfil(
            rotulo: 'Massa Corporal',
            valor: _medida(widget.pesoKg, 'kg'),
          ),
          const Spacer(),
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
