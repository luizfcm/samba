import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../funcionalidades/medicao/aplicacao/gerenciador_equipamento.dart';
import '../../../nucleo/ble/conexao_equipamento.dart';
import '../app_colors.dart';
import '../mensagens_erro.dart';
import 'avisos_equipamento.dart';
import 'barra_bateria.dart';
import 'samba_botao.dart';
import 'samba_campo.dart';

/// Percentual de carga da bateria do equipamento, ou nulo quando não é
/// conhecido (sem bateria, sem INA226, firmware sem a característica ou ainda
/// sem leitura). A barra trata nulo como "desconhecido".
int? percentualBateria(GerenciadorEquipamento gerenciador) =>
    gerenciador.bateria?.cargaPercentual;

/// O que as telas mostram sobre a conexão, calculado a partir do gerenciador
/// para que a pílula, o cartão do teste e o painel digam a mesma coisa.
class ResumoConexao {
  const ResumoConexao._({
    required this.texto,
    required this.simulado,
    required this.conectado,
    required this.ocupado,
    required this.bateriaPercentual,
  });

  factory ResumoConexao.de(GerenciadorEquipamento gerenciador) {
    final simulado = gerenciador.modo == ModoAquisicao.simulado;
    final estado = gerenciador.estado;
    final nome = gerenciador.equipamento?.nome ?? '';
    final String texto;
    if (simulado) {
      texto = 'Dados simulados';
    } else {
      texto = switch (estado) {
        EstadoConexao.procurando => 'Procurando...',
        EstadoConexao.conectando => 'Conectando...',
        EstadoConexao.conectado => nome.isEmpty ? 'SAMBA' : nome,
        EstadoConexao.desconectado => 'Equipamento desconectado',
      };
    }
    return ResumoConexao._(
      texto: texto,
      simulado: simulado,
      conectado: !simulado && estado == EstadoConexao.conectado,
      ocupado:
          !simulado &&
          (estado == EstadoConexao.procurando ||
              estado == EstadoConexao.conectando),
      bateriaPercentual: percentualBateria(gerenciador),
    );
  }

  final String texto;

  /// As medições usam dados gerados, sem o equipamento.
  final bool simulado;

  /// Equipamento Bluetooth conectado, no modo Bluetooth.
  final bool conectado;

  /// Busca ou conexão em andamento.
  final bool ocupado;

  final int? bateriaPercentual;

  /// Dá para iniciar uma medição agora.
  bool get pronto => simulado || conectado;

  int? get bateriaNivel {
    final percentual = bateriaPercentual;
    return percentual == null ? null : nivelBateria(percentual);
  }
}

class PilulaConexao extends StatelessWidget {
  const PilulaConexao({super.key, required this.gerenciador});

  final GerenciadorEquipamento gerenciador;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: gerenciador,
      builder: (context, _) {
        final resumo = ResumoConexao.de(gerenciador);
        final nivel = resumo.bateriaNivel;
        final bateriaBaixa = resumo.conectado && nivel != null && nivel <= 1;

        return Material(
          color: Colors.white12,
          shape: const StadiumBorder(side: BorderSide(color: Colors.white24)),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: () =>
                mostrarPainelConexao(context, gerenciador: gerenciador),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _icone(resumo),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      resumo.texto,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.branco,
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  if (resumo.conectado) ...[
                    const SizedBox(width: 10),
                    BarraBateria(nivel: nivel),
                  ],
                  if (bateriaBaixa) ...[
                    const SizedBox(width: 8),
                    const Text(
                      'Bateria baixa',
                      style: TextStyle(
                        color: Color(0xFFFF8A80),
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  static Widget _icone(ResumoConexao resumo) {
    if (resumo.ocupado) {
      return const SizedBox(
        width: 16,
        height: 16,
        child: CircularProgressIndicator(
          strokeWidth: 2,
          color: AppColors.branco,
        ),
      );
    }
    if (resumo.simulado) {
      return const Icon(
        Icons.science_outlined,
        size: 18,
        color: Colors.white70,
      );
    }
    if (resumo.conectado) {
      return const Icon(
        Icons.bluetooth_connected,
        size: 18,
        color: AppColors.verdeLimao,
      );
    }
    return const Icon(
      Icons.bluetooth_disabled,
      size: 18,
      color: Colors.white70,
    );
  }
}

/// Abre o painel de conexão com o equipamento: procurar, conectar, tarar,
/// desconectar e escolher os dados simulados.
Future<void> mostrarPainelConexao(
  BuildContext context, {
  required GerenciadorEquipamento gerenciador,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.branco,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
    ),
    builder: (contexto) => _PainelConexao(gerenciador: gerenciador),
  );
}

class _PainelConexao extends StatefulWidget {
  const _PainelConexao({required this.gerenciador});

  final GerenciadorEquipamento gerenciador;

  @override
  State<_PainelConexao> createState() => _PainelConexaoState();
}

class _PainelConexaoState extends State<_PainelConexao> {
  String? _erro;

  /// Já houve uma busca neste painel, para dizer "nenhum encontrado" em vez
  /// de repetir a instrução inicial.
  bool _buscou = false;
  bool _tarando = false;

  GerenciadorEquipamento get _gerenciador => widget.gerenciador;

  Future<void> _procurar() async {
    setState(() => _erro = null);
    try {
      await _gerenciador.procurar();
      if (mounted) setState(() => _buscou = true);
    } catch (erro) {
      if (mounted) {
        setState(() {
          _buscou = false;
          _erro = descreverErro(erro);
        });
      }
    }
  }

  Future<void> _conectar(EquipamentoEncontrado equipamento) async {
    setState(() => _erro = null);
    try {
      await _gerenciador.conectar(equipamento);
    } catch (erro) {
      if (mounted) setState(() => _erro = descreverErro(erro));
    }
  }

  Future<void> _tarar() async {
    setState(() {
      _erro = null;
      _tarando = true;
    });
    try {
      await _gerenciador.tarar();
    } catch (erro) {
      if (mounted) setState(() => _erro = descreverErro(erro));
    } finally {
      if (mounted) setState(() => _tarando = false);
    }
  }

  Future<void> _desconectar() async {
    setState(() => _erro = null);
    try {
      await _gerenciador.desconectar();
    } catch (erro) {
      if (mounted) setState(() => _erro = descreverErro(erro));
    }
  }

  void _alternarSimulado(bool simulado) {
    setState(() => _erro = null);
    _gerenciador.modo = simulado
        ? ModoAquisicao.simulado
        : ModoAquisicao.bluetooth;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _gerenciador,
      builder: (contexto, _) {
        final resumo = ResumoConexao.de(_gerenciador);
        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            24,
            24,
            24,
            24 + MediaQuery.of(contexto).padding.bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Equipamento',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w500,
                  color: AppColors.azulEscuro,
                ),
              ),
              const SizedBox(height: 16),
              if (kDebugMode) ...[
                _SeletorSimulado(
                  simulado: resumo.simulado,
                  onChanged: _alternarSimulado,
                ),
                const SizedBox(height: 12),
              ],
              ..._conteudo(contexto, resumo),
              if (_erro != null) SambaErro(_erro!),
              const SizedBox(height: 24),
              ..._botoes(contexto, resumo),
            ],
          ),
        );
      },
    );
  }

  List<Widget> _conteudo(BuildContext contexto, ResumoConexao resumo) {
    if (resumo.simulado) {
      return const [
        _Caixa(
          child: Row(
            children: [
              Icon(Icons.science_outlined, color: AppColors.azulEscuro),
              SizedBox(width: 12),
              Expanded(
                child: Text(
                  'As medições usam dados gerados, sem o equipamento. '
                  'Serve para demonstrações e testes.',
                  style: _estiloSecundario,
                ),
              ),
            ],
          ),
        ),
      ];
    }

    switch (_gerenciador.estado) {
      case EstadoConexao.procurando:
        return const [
          _Caixa(
            child: _LinhaCarregando(
              texto: 'Procurando equipamento SAMBA (até 5 s)',
            ),
          ),
        ];
      case EstadoConexao.conectando:
        return const [
          _Caixa(child: _LinhaCarregando(texto: 'Conectando ao equipamento')),
        ];
      case EstadoConexao.conectado:
        return _conteudoConectado(resumo);
      case EstadoConexao.desconectado:
        return _conteudoDesconectado();
    }
  }

  List<Widget> _conteudoDesconectado() {
    final encontrados = _gerenciador.encontrados;
    if (encontrados.isEmpty) {
      return [
        _Caixa(
          child: Row(
            children: [
              const Icon(Icons.bluetooth_disabled, color: AppColors.cinza),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  _buscou
                      ? 'Nenhum equipamento SAMBA encontrado. Ligue-o, '
                            'aproxime o celular e procure de novo.'
                      : 'Nenhum equipamento. Ligue-o e toque em procurar.',
                  style: const TextStyle(fontSize: 14, color: AppColors.cinza),
                ),
              ),
            ],
          ),
        ),
      ];
    }
    return [
      const Text(
        'Toque no equipamento para conectar',
        style: _estiloSecundario,
      ),
      const SizedBox(height: 8),
      for (final equipamento in encontrados)
        _ItemEquipamento(
          equipamento: equipamento,
          onTap: () => _conectar(equipamento),
        ),
    ];
  }

  List<Widget> _conteudoConectado(ResumoConexao resumo) {
    final percentual = resumo.bateriaPercentual;
    final estado = _gerenciador.ultimoEstado;
    return [
      _Caixa(
        child: Row(
          children: [
            const Icon(Icons.bluetooth_connected, color: AppColors.azulEscuro),
            const SizedBox(width: 12),
            Expanded(child: Text(resumo.texto, style: _estilo)),
            BarraBateria(
              nivel: resumo.bateriaNivel,
              corCheia: AppColors.verdeAgua,
              corVazia: Colors.black12,
            ),
            if (percentual != null) ...[
              const SizedBox(width: 8),
              Text('$percentual%', style: _estilo),
            ],
          ],
        ),
      ),
      AvisosEquipamento(estado: estado),
      const SizedBox(height: 16),
      const Text(
        'Para tarar, deixe o equipamento sem carga. No salto, a plataforma '
        'vazia, antes de a pessoa subir.',
        style: _estiloSecundario,
      ),
    ];
  }

  List<Widget> _botoes(BuildContext contexto, ResumoConexao resumo) {
    final concluir = SambaBotao(
      rotulo: 'Concluir',
      onPressed: () => Navigator.pop(contexto),
    );

    if (resumo.simulado) return [concluir];

    switch (_gerenciador.estado) {
      case EstadoConexao.procurando:
        return const [
          SambaBotao(
            rotulo: 'Procurando',
            rotuloCarregando: 'Procurando...',
            carregando: true,
            onPressed: null,
          ),
        ];
      case EstadoConexao.conectando:
        return const [
          SambaBotao(
            rotulo: 'Conectando',
            rotuloCarregando: 'Conectando...',
            carregando: true,
            onPressed: null,
          ),
        ];
      case EstadoConexao.conectado:
        final estado = _gerenciador.ultimoEstado;
        final tarando = _tarando || (estado?.taraEmAndamento ?? false);
        final medindo = estado?.aquisicaoEmAndamento ?? false;
        return [
          SambaBotaoContorno(
            rotulo: tarando ? 'Tarando...' : 'Tarar',
            onPressed: tarando || medindo ? null : _tarar,
          ),
          const SizedBox(height: 10),
          concluir,
          const SizedBox(height: 10),
          SambaBotaoContorno(rotulo: 'Desconectar', onPressed: _desconectar),
        ];
      case EstadoConexao.desconectado:
        final jaBuscou = _buscou || _gerenciador.encontrados.isNotEmpty;
        return [
          SambaBotao(
            rotulo: jaBuscou ? 'Procurar novamente' : 'Procurar equipamento',
            onPressed: _procurar,
          ),
          const SizedBox(height: 10),
          SambaBotaoContorno(
            rotulo: 'Fechar',
            onPressed: () => Navigator.pop(contexto),
          ),
        ];
    }
  }

  static const _estilo = TextStyle(
    fontSize: 16,
    fontWeight: FontWeight.w600,
    color: AppColors.azulEscuro,
  );

  static const _estiloSecundario = TextStyle(
    fontSize: 14,
    color: AppColors.cinza,
  );
}

class _SeletorSimulado extends StatelessWidget {
  const _SeletorSimulado({required this.simulado, required this.onChanged});

  final bool simulado;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Usar dados simulados',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: AppColors.azulEscuro,
                ),
              ),
              Text(
                'Para demonstrações e testes, sem o equipamento',
                style: TextStyle(fontSize: 12, color: AppColors.cinza),
              ),
            ],
          ),
        ),
        Switch(value: simulado, onChanged: onChanged),
      ],
    );
  }
}

class _Caixa extends StatelessWidget {
  const _Caixa({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.cinzaClaro,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.azulEscuro, width: 1.5),
      ),
      child: child,
    );
  }
}

class _LinhaCarregando extends StatelessWidget {
  const _LinhaCarregando({required this.texto});

  final String texto;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const SizedBox(
          width: 20,
          height: 20,
          child: CircularProgressIndicator(
            strokeWidth: 2.5,
            color: AppColors.azulEscuro,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            texto,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: AppColors.azulEscuro,
            ),
          ),
        ),
      ],
    );
  }
}

class _ItemEquipamento extends StatelessWidget {
  const _ItemEquipamento({required this.equipamento, required this.onTap});

  final EquipamentoEncontrado equipamento;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final nome = equipamento.nome.isEmpty
        ? 'Equipamento sem nome'
        : equipamento.nome;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: AppColors.cinzaClaro,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: AppColors.azulEscuro, width: 1.5),
        ),
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                const Icon(Icons.bluetooth, color: AppColors.azulEscuro),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        nome,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: AppColors.azulEscuro,
                        ),
                      ),
                      Text(
                        '${equipamento.identificador} · '
                        '${equipamento.rssiDbm} dBm',
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.cinza,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right, color: AppColors.azulEscuro),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
