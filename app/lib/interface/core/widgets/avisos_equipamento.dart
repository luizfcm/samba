import 'package:flutter/material.dart';

import '../../../nucleo/ble/estado_equipamento.dart';
import '../app_colors.dart';

enum _NivelAviso { forte, atencao, discreto }

/// Avisos do estado do equipamento: falha no conversor da célula (forte),
/// calibração de fábrica (discreto e permanente) e tara em andamento. O modo
/// bruto não gera aviso. Sem [estado], não mostra nada.
class AvisosEquipamento extends StatelessWidget {
  const AvisosEquipamento({super.key, required this.estado});

  final EstadoEquipamento? estado;

  @override
  Widget build(BuildContext context) {
    final estadoAtual = estado;
    if (estadoAtual == null) return const SizedBox.shrink();

    final avisos = <Widget>[
      if (estadoAtual.erroAdc)
        const _Aviso(
          nivel: _NivelAviso.forte,
          texto:
              'Falha no conversor da célula de carga. A medição não é '
              'confiável.',
        ),
      if (estadoAtual.taraEmAndamento) const _AvisoTara(),
      if (estadoAtual.semCalibracao)
        const _Aviso(
          nivel: _NivelAviso.discreto,
          texto:
              'Calibração de fábrica, sem massas conhecidas: os valores em N '
              'são aproximados.',
        ),
    ];
    if (avisos.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < avisos.length; i++) ...[
            if (i > 0) const SizedBox(height: 8),
            avisos[i],
          ],
        ],
      ),
    );
  }
}

/// Avisos da medição já feita, para o resultado: amostras acima do limite da
/// célula, amostras com erro no conversor, calibração de fábrica, medição
/// interrompida, falha ao parar o equipamento e força do salto que não bate
/// com o tempo de voo.
class AvisosResultado extends StatelessWidget {
  const AvisosResultado({
    super.key,
    this.amostrasSaturadas = 0,
    this.amostrasComErroAdc = 0,
    this.semCalibracao = false,
    this.motivoInterrupcao,
    this.avisoFinalizacao,
    this.saltosComForcaInconsistente = 0,
  });

  final int amostrasSaturadas;
  final int amostrasComErroAdc;
  final bool semCalibracao;
  final String? motivoInterrupcao;
  final String? avisoFinalizacao;
  final int saltosComForcaInconsistente;

  @override
  Widget build(BuildContext context) {
    final motivo = motivoInterrupcao;
    final finalizacao = avisoFinalizacao;
    final avisos = <Widget>[
      if (motivo != null)
        _Aviso(
          nivel: _NivelAviso.atencao,
          texto: 'Medição interrompida: $motivo Este é o resultado parcial.',
        ),
      if (amostrasComErroAdc > 0)
        _Aviso(
          nivel: _NivelAviso.forte,
          texto:
              '${_amostras(amostrasComErroAdc)} com erro no conversor da '
              'célula. Os valores desta medição não são confiáveis.',
        ),
      if (amostrasSaturadas > 0)
        _Aviso(
          nivel: _NivelAviso.atencao,
          texto:
              'A força passou do limite da célula em '
              '${_amostras(amostrasSaturadas)}. O pico foi cortado e pode '
              'estar subestimado.',
        ),
      if (finalizacao != null)
        _Aviso(
          nivel: _NivelAviso.atencao,
          texto: 'O equipamento não confirmou a parada: $finalizacao',
        ),
      if (saltosComForcaInconsistente > 0)
        const _Aviso(
          nivel: _NivelAviso.atencao,
          texto:
              'A leitura de força da plataforma não bateu com o tempo de '
              'voo. As métricas de força foram ocultadas; as alturas valem.',
        ),
      if (semCalibracao)
        const _Aviso(
          nivel: _NivelAviso.discreto,
          texto:
              'Equipamento sem calibração com massas: os valores em N são '
              'aproximados.',
        ),
    ];
    if (avisos.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < avisos.length; i++) ...[
            if (i > 0) const SizedBox(height: 8),
            avisos[i],
          ],
        ],
      ),
    );
  }

  static String _amostras(int quantidade) =>
      quantidade == 1 ? '1 amostra' : '$quantidade amostras';
}

class _Aviso extends StatelessWidget {
  const _Aviso({required this.nivel, required this.texto});

  final _NivelAviso nivel;
  final String texto;

  static const _fundoAtencao = Color(0xFFFFF4E0);
  static const _bordaAtencao = Color(0xFFB26A00);
  static const _fundoForte = Color(0xFFFDECEA);

  @override
  Widget build(BuildContext context) {
    if (nivel == _NivelAviso.discreto) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 1),
            child: Icon(Icons.info_outline, size: 14, color: AppColors.cinza),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              texto,
              style: const TextStyle(fontSize: 12, color: AppColors.cinza),
            ),
          ),
        ],
      );
    }

    final forte = nivel == _NivelAviso.forte;
    final cor = forte ? AppColors.erro : _bordaAtencao;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: forte ? _fundoForte : _fundoAtencao,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: cor, width: 1.5),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            forte ? Icons.error_outline : Icons.warning_amber_rounded,
            size: 20,
            color: cor,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              texto,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: cor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AvisoTara extends StatelessWidget {
  const _AvisoTara();

  @override
  Widget build(BuildContext context) {
    return const Row(
      children: [
        SizedBox(
          width: 14,
          height: 14,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: AppColors.azulEscuro,
          ),
        ),
        SizedBox(width: 8),
        Text(
          'Tarando…',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: AppColors.azulEscuro,
          ),
        ),
      ],
    );
  }
}
