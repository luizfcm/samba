import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../nucleo/autenticacao/diagnostico_cadastro.dart';
import '../core/app_colors.dart';
import '../core/widgets/samba_botao.dart';
import '../core/widgets/samba_campo.dart';
import '../core/widgets/samba_pagina.dart';

class InfoView extends StatefulWidget {
  const InfoView({super.key, required this.aoConcluir});

  final Future<bool> Function(Map<String, dynamic> dadosAtleta) aoConcluir;

  @override
  State<InfoView> createState() => _InfoViewState();
}

class _InfoViewState extends State<InfoView> {
  final _pesoController = TextEditingController();
  final _alturaController = TextEditingController();
  final _nascimentoController = TextEditingController();

  bool _salvando = false;
  String? _erro;

  @override
  void dispose() {
    _pesoController.dispose();
    _alturaController.dispose();
    _nascimentoController.dispose();
    super.dispose();
  }

  String? _validar() {
    final pesoTexto = _pesoController.text.trim().replaceAll(',', '.');
    final alturaTexto = _alturaController.text.trim().replaceAll(',', '.');

    if (pesoTexto.isEmpty || alturaTexto.isEmpty) {
      return 'Preencha seu peso e altura para continuar';
    }

    final peso = double.tryParse(pesoTexto);
    if (peso == null || !peso.isFinite || peso < 20 || peso > 300) {
      return 'Informe um peso válido em kg (ex: 70,5)';
    }

    final altura = double.tryParse(alturaTexto);
    if (altura == null || !altura.isFinite || altura < 100 || altura > 250) {
      return 'Informe uma altura válida em cm (ex: 175)';
    }

    return null;
  }

  Future<void> _concluirCadastro() async {
    if (_salvando) return;
    registrarCadastro('Segunda tela: tentativa de cadastro');
    final erro = _validar();
    setState(() => _erro = erro);
    if (erro != null) {
      registrarCadastro('Segunda tela: validação local bloqueou o cadastro');
      return;
    }

    setState(() => _salvando = true);

    final nascimento = _nascimentoController.text.trim();
    var fase = 'preparação dos dados';
    try {
      final dadosAtleta = {
        'peso_kg': double.parse(
          _pesoController.text.trim().replaceAll(',', '.'),
        ),
        'altura_cm': double.parse(
          _alturaController.text.trim().replaceAll(',', '.'),
        ),
        if (nascimento.isNotEmpty) 'nascimento': nascimento,
      };
      fase = 'chamada ao serviço';
      final sessaoIniciada = await widget.aoConcluir(dadosAtleta);
      fase = 'interface após retorno do serviço';
      if (!mounted || sessaoIniciada) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Verifique seu e-mail e confirme o cadastro antes de entrar.',
          ),
          duration: Duration(seconds: 8),
        ),
      );
      Navigator.of(context).popUntil((route) => route.isFirst);
    } on AuthException catch (erro) {
      registrarCadastro('Segunda tela: falha na fase $fase');
      _mostrarErro(switch (erro.code) {
        'weak_password' => 'Escolha uma senha mais forte e tente novamente.',
        'user_already_exists' ||
        'email_exists' => 'Já existe uma conta com este e-mail.',
        _ => 'Não foi possível concluir o cadastro. Tente novamente.',
      });
    } catch (erro) {
      registrarCadastro(
        'Segunda tela: falha na fase $fase tipo=${erro.runtimeType}',
      );
      _mostrarErro(
        'Não foi possível concluir o cadastro. Verifique sua conexão.',
      );
    } finally {
      if (mounted) setState(() => _salvando = false);
    }
  }

  void _mostrarErro(String mensagem) {
    if (mounted) setState(() => _erro = mensagem);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(canPop: !_salvando, child: _pagina());
  }

  Widget _pagina() {
    return SambaPagina(
      cabecalho: SambaTopo(titulo: 'Cadastro', mostrarVoltar: !_salvando),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Flexible(
                child: Text(
                  'Dados do Atleta',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: AppColors.azulEscuro,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: AppColors.azulEscuro,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Text(
                  'Passo 2 de 2',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: AppColors.verdeLimao,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Essas informações são essenciais para calcular a potência e os parâmetros dos seus saltos..',
            style: TextStyle(fontSize: 14, color: AppColors.cinza),
          ),
          const SizedBox(height: 20),
          const SizedBox(height: 24),
          SambaCampo(
            controller: _pesoController,
            hint: 'Peso (kg) — ex: 72,5',
            icone: Icons.monitor_weight_outlined,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            textInputAction: TextInputAction.next,
          ),
          const SizedBox(height: 14),
          SambaCampo(
            controller: _alturaController,
            hint: 'Altura (cm) — ex: 175',
            icone: Icons.height_rounded,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.next,
          ),
          const SizedBox(height: 14),
          SambaCampo(
            controller: _nascimentoController,
            hint: 'Data de nascimento (opcional)',
            icone: Icons.cake_outlined,
            keyboardType: TextInputType.datetime,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _concluirCadastro(),
          ),
          if (_erro != null) SambaErro(_erro!),
          const Spacer(),
          const SizedBox(height: 24),
          SambaBotao(
            rotulo: 'Concluir Cadastro',
            rotuloCarregando: 'Salvando...',
            carregando: _salvando,
            onPressed: _concluirCadastro,
          ),
        ],
      ),
    );
  }
}
