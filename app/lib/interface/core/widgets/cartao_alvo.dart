import 'package:flutter/material.dart';

import '../app_colors.dart';
import '../estado_alvo.dart';
import 'samba_cartao.dart';

/// Cartão da força-alvo da medição. Sem alvo, convida a definir um; com alvo,
/// vira uma barra de progresso que enche até o alvo e fica verde-limão ao
/// atingi-lo.
class CartaoAlvo extends StatelessWidget {
  const CartaoAlvo({
    super.key,
    required this.alvoN,
    required this.forcaN,
    required this.onTap,
  });

  final double? alvoN;
  final double? forcaN;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final alvo = alvoN;
    if (alvo == null) return _semAlvo();

    final forca = forcaN;
    final estado = estadoDoAlvo(forca, alvo);
    final cor = estado.corCurva;
    final destacado = estado != EstadoAlvo.abaixo;
    final corTexto = destacado ? cor : AppColors.branco;
    final fracao = forca == null
        ? 0.0
        : (forca / alvo).clamp(0.0, 1.0).toDouble();
    final percentual = forca == null ? '—' : '${(forca / alvo * 100).round()}%';
    final alvoTexto = '${alvo.round()} N';
    final titulo = switch (estado) {
      EstadoAlvo.abaixo => 'Alvo: $alvoTexto',
      EstadoAlvo.atingido => 'Alvo atingido · $alvoTexto',
    };
    final icone = switch (estado) {
      EstadoAlvo.abaixo => Icons.flag,
      EstadoAlvo.atingido => Icons.check_circle,
    };

    return SambaCartao(
      raio: 24,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      cor: AppColors.azulEscuro,
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                icone,
                size: 20,
                color: destacado ? cor : AppColors.verdeAgua,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  titulo,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: corTexto,
                    fontWeight: FontWeight.w600,
                    fontSize: 16,
                  ),
                ),
              ),
              Text(
                percentual,
                style: TextStyle(
                  color: corTexto,
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 6,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(3),
              ),
              child: FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: fracao,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: cor,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _semAlvo() {
    return SambaCartao(
      raio: 30,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      cor: AppColors.cinzaClaro,
      onTap: onTap,
      child: const Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.flag, size: 20, color: AppColors.azulEscuro),
          SizedBox(width: 8),
          Text(
            'Definir força-alvo',
            style: TextStyle(
              color: AppColors.azulEscuro,
              fontWeight: FontWeight.w600,
              fontSize: 16,
            ),
          ),
        ],
      ),
    );
  }
}
