import 'package:flutter/material.dart';

import '../app_colors.dart';
import 'samba_cartao.dart';

/// Widget que mostra uma métrica com título, valor e subtítulo.
class SambaMetrica extends StatelessWidget {
  const SambaMetrica({
    super.key,
    required this.titulo,
    required this.valor,
    this.subtitulo,
    this.destaque = false,
    this.compacto = false,
  });

  final String titulo;
  final String valor;
  final String? subtitulo;
  final bool destaque;
  final bool compacto;

  @override
  Widget build(BuildContext context) {
    // Sobre o verde-limão, o cinza do título e o verde-água do subtítulo
    // ficam apagados; no destaque tudo usa o azul escuro.
    final corTitulo = destaque ? AppColors.azulEscuro : AppColors.cinza;
    final corSubtitulo = destaque ? AppColors.azulEscuro : AppColors.verdeAgua;

    return SambaCartao(
      cor: destaque ? AppColors.verdeLimao : AppColors.cinzaClaro,
      padding: compacto
          ? const EdgeInsets.symmetric(horizontal: 12, vertical: 10)
          : const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            titulo,
            style: TextStyle(
              color: corTitulo,
              fontSize: 12,
              fontWeight: destaque ? FontWeight.w600 : FontWeight.w500,
            ),
          ),
          SizedBox(height: compacto ? 4 : 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              valor,
              style: TextStyle(
                color: AppColors.azulEscuro,
                fontSize: compacto ? 20 : 22,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          if (subtitulo != null) ...[
            const SizedBox(height: 4),
            Text(
              subtitulo!,
              style: TextStyle(
                color: corSubtitulo,
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Widget que mostra uma grade de métricas, com 2 métricas por linha.
class SambaGradeMetricas extends StatelessWidget {
  const SambaGradeMetricas({super.key, required this.cartoes});

  final List<Widget> cartoes;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < cartoes.length; i += 2) ...[
          if (i > 0) const SizedBox(height: 12),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: cartoes[i]),
                const SizedBox(width: 12),
                Expanded(
                  child: i + 1 < cartoes.length
                      ? cartoes[i + 1]
                      : const SizedBox.shrink(),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
