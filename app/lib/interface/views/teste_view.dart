import 'package:flutter/material.dart';

import '../../funcionalidades/medicao/aplicacao/gerenciador_equipamento.dart';
import '../../funcionalidades/medicao/dominio/exercicio.dart';
import '../core/app_colors.dart';
import '../core/widgets/avisos_equipamento.dart';
import '../core/widgets/barra_bateria.dart';
import '../core/widgets/samba_botao.dart';
import '../core/widgets/samba_campo.dart';
import '../core/widgets/samba_cartao.dart';
import '../core/widgets/samba_pagina.dart';
import '../core/widgets/status_conexao.dart';

class TesteView extends StatefulWidget {
  const TesteView({super.key, required this.gerenciador});

  final GerenciadorEquipamento gerenciador;

  @override
  State<TesteView> createState() => _TesteViewState();
}

class _TesteViewState extends State<TesteView> {
  String tipoExercicio = 'Remada';
  bool _tentouIniciar = false;

  GerenciadorEquipamento get _gerenciador => widget.gerenciador;

  Exercicio get _exercicio => switch (tipoExercicio) {
    'Salto Vertical' => Exercicio.salto,
    'Extensora' => Exercicio.extensora,
    'Levantamento Terra' => Exercicio.terra,
    _ => Exercicio.remada,
  };

  void _iniciar() {
    if (!ResumoConexao.de(_gerenciador).pronto) {
      setState(() => _tentouIniciar = true);
      mostrarPainelConexao(context, gerenciador: _gerenciador);
      return;
    }
    Navigator.pushNamed(context, '/medicao', arguments: _exercicio);
  }

  @override
  Widget build(BuildContext context) {
    return SambaPagina(
      rolavel: false,
      cabecalho: const SambaTopo(titulo: 'Novo Teste'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _CartaoConexao(
                    gerenciador: _gerenciador,
                    onTap: () => mostrarPainelConexao(
                      context,
                      gerenciador: _gerenciador,
                    ),
                  ),
                  ListenableBuilder(
                    listenable: _gerenciador,
                    builder: (context, _) => AvisosEquipamento(
                      estado: ResumoConexao.de(_gerenciador).conectado
                          ? _gerenciador.ultimoEstado
                          : null,
                    ),
                  ),
                  const SizedBox(height: 28),
                  const Text(
                    'Selecione a Modalidade',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: AppColors.azulEscuro,
                    ),
                  ),
                  const SizedBox(height: 14),
                  _opcaoModalidade('Remada'),
                  const SizedBox(height: 10),
                  _opcaoModalidade('Extensora'),
                  const SizedBox(height: 10),
                  _opcaoModalidade('Salto Vertical'),
                  const SizedBox(height: 16),
                ],
              ),
            ),
          ),
          ListenableBuilder(
            listenable: _gerenciador,
            builder: (context, _) {
              final bloqueado =
                  _tentouIniciar && !ResumoConexao.de(_gerenciador).pronto;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (bloqueado)
                    const SambaErro('Conecte o equipamento para iniciar'),
                  const SizedBox(height: 10),
                  SambaBotao(rotulo: 'Iniciar Medição', onPressed: _iniciar),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _opcaoModalidade(String valor) {
    final selecionado = tipoExercicio == valor;
    return InkWell(
      onTap: () => setState(() => tipoExercicio = valor),
      borderRadius: BorderRadius.circular(30),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        decoration: BoxDecoration(
          color: selecionado ? AppColors.azulEscuro : AppColors.cinzaClaro,
          borderRadius: BorderRadius.circular(30),
          border: Border.all(color: AppColors.azulEscuro, width: 1.5),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              valor,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: selecionado ? AppColors.branco : AppColors.azulEscuro,
              ),
            ),
            Icon(
              selecionado ? Icons.radio_button_checked : Icons.radio_button_off,
              color: selecionado ? AppColors.verdeLimao : AppColors.azulEscuro,
            ),
          ],
        ),
      ),
    );
  }
}

class _CartaoConexao extends StatelessWidget {
  const _CartaoConexao({required this.gerenciador, required this.onTap});

  final GerenciadorEquipamento gerenciador;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: gerenciador,
      builder: (context, _) {
        final resumo = ResumoConexao.de(gerenciador);
        final pronto = resumo.pronto;

        final String subtitulo;
        if (resumo.conectado || resumo.simulado || resumo.ocupado) {
          subtitulo = resumo.texto;
        } else {
          subtitulo = 'Toque para conectar';
        }

        final IconData icone;
        if (resumo.simulado) {
          icone = Icons.science_outlined;
        } else if (resumo.conectado) {
          icone = Icons.bluetooth_connected;
        } else {
          icone = Icons.bluetooth_disabled;
        }

        return SambaCartao(
          cor: pronto ? AppColors.azulEscuro : AppColors.cinzaClaro,
          onTap: onTap,
          child: Row(
            children: [
              CircleAvatar(
                backgroundColor: pronto
                    ? AppColors.verdeLimao
                    : AppColors.cinza,
                child: resumo.ocupado
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: AppColors.branco,
                        ),
                      )
                    : Icon(
                        icone,
                        color: pronto ? AppColors.azulEscuro : AppColors.branco,
                      ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Status do Dispositivo',
                      style: TextStyle(
                        color: pronto ? AppColors.cinzaClaro : AppColors.cinza,
                        fontSize: 12,
                      ),
                    ),
                    Text(
                      subtitulo,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: pronto ? AppColors.branco : AppColors.azulEscuro,
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                  ],
                ),
              ),
              if (resumo.conectado)
                BarraBateria(nivel: resumo.bateriaNivel)
              else if (!resumo.simulado)
                const Icon(Icons.power_settings_new, color: AppColors.cinza),
            ],
          ),
        );
      },
    );
  }
}
