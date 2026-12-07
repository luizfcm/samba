import 'package:flutter/material.dart';

import '../../../funcionalidades/medicao/aplicacao/resumo_sessao.dart';
import '../app_colors.dart';
import '../formatacao.dart';
import 'samba_metrica.dart';

String _saltos(int quantidade) =>
    quantidade == 1 ? '1 salto' : '$quantidade saltos';

// Widget que exibe os cartões de resumo de uma sessão de medição.
class CartoesResumo extends StatelessWidget {
  const CartoesResumo({
    super.key,
    required this.resumo,
    required this.destaque,
  });

  final ResumoSessao resumo;
  final String destaque;

  @override
  Widget build(BuildContext context) {
    return switch (resumo) {
      ResumoIsometria r => SambaGradeMetricas(
        cartoes: [
          SambaMetrica(
            titulo: 'Força de Pico',
            valor: destaque,
            subtitulo: 'máximo da sessão',
          ),
          SambaMetrica(
            titulo: 'Média dos picos',
            valor: formatarValor(r.mediaPicosN, 0, 'N'),
            subtitulo: '${r.repeticoes} repetições',
          ),
          SambaMetrica(
            titulo: 'RFD máxima',
            valor: formatarValor(r.rfdMaximaNPorS, 0, 'N/s'),
            subtitulo: 'repetição de maior pico',
          ),
          SambaMetrica(
            titulo: 'RFD máxima relativa',
            valor: formatarValor(r.rfdMaximaPercentualPorS, 0, '%Fmáx/s'),
            subtitulo: 'repetição de maior pico',
          ),
          SambaMetrica(
            titulo: 'Força sustentada',
            valor: formatarValor(r.forcaSustentadaN, 0, 'N'),
            subtitulo: 'maior média em 1 s',
          ),
          SambaMetrica(
            titulo: 'Variabilidade',
            valor: formatarValor(r.coeficienteVariacaoPercentual, 1, '%'),
            subtitulo: 'nesse trecho de 1 s',
          ),
        ],
      ),
      ResumoSalto r => SambaGradeMetricas(
        cartoes: [
          SambaMetrica(
            titulo: 'Altura do salto',
            valor: destaque,
            subtitulo: 'melhor de ${_saltos(r.saltos)}',
          ),
          SambaMetrica(
            titulo: 'Altura média',
            valor: formatarAlturaCm(r.alturaMediaM),
            subtitulo: 'média de ${_saltos(r.saltos)}',
          ),
          SambaMetrica(
            titulo: 'Velocidade de decolagem',
            valor: formatarValor(r.velocidadeDecolagemMs, 2, 'm/s'),
            subtitulo: 'pelo tempo de voo · melhor salto',
          ),
          SambaMetrica(
            titulo: 'Potência estimada',
            valor: formatarValor(r.potenciaEstimadaW, 0, 'W'),
            subtitulo: r.potenciaEstimadaW == null && r.melhorAlturaM != null
                ? 'informe sua massa corporal no perfil'
                : 'potência de pico estimada · melhor salto',
          ),
          SambaMetrica(
            titulo: 'Índice de fadiga',
            valor: formatarValor(r.indiceFadigaPercentual, 1, '%'),
            subtitulo: 'queda em relação ao melhor salto',
          ),
          SambaMetrica(
            titulo: 'Tempo de voo',
            valor: formatarValor(r.tempoVooS, 2, 's'),
            subtitulo: 'melhor salto',
          ),
        ],
      ),
      ResumoNaoProcessado(:final motivo) => Text(
        motivo,
        style: const TextStyle(color: AppColors.cinza, fontSize: 14),
      ),
    };
  }
}
