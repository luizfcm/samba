import 'package:flutter/material.dart';

import '../../nucleo/autenticacao/peso_da_conta.dart';
import '../../nucleo/autenticacao/servico_autenticacao.dart';
import '../core/app_colors.dart';
import '../core/formatacao.dart';
import '../core/validacoes.dart';
import '../core/widgets/samba_botao.dart';
import '../core/widgets/samba_campo.dart';
import '../core/widgets/samba_pagina.dart';

/// Edição dos dados da conta atual. Ao salvar, grava na conta e volta com
/// `true`; ao cancelar ou com erro, nada muda na conta.
class EditarPerfilView extends StatefulWidget {
  const EditarPerfilView({super.key, required this.autenticacao});

  final ServicoAutenticacao autenticacao;

  @override
  State<EditarPerfilView> createState() => _EditarPerfilViewState();
}

class _EditarPerfilViewState extends State<EditarPerfilView> {
  late final TextEditingController _nome;
  late final TextEditingController _altura;
  late final TextEditingController _peso;
  late final String _email;

  String? _erroNome;
  String? _erroAltura;
  String? _erroPeso;
  String? _erroSalvar;
  bool _salvando = false;

  @override
  void initState() {
    super.initState();
    final conta = widget.autenticacao.usuarioAtual;
    final dados = conta?.userMetadata;
    final nome = dados?['nome'];
    final altura = dados?['altura_cm'];
    final peso = pesoDaConta(dados);
    _email = conta?.email ?? '';
    _nome = TextEditingController(text: nome is String ? nome : '');
    _altura = TextEditingController(
      text: altura is num && altura.isFinite
          ? formatarNumeroCurto(altura.toDouble())
          : '',
    );
    _peso = TextEditingController(
      text: peso == null ? '' : formatarNumeroCurto(peso),
    );
  }

  @override
  void dispose() {
    _nome.dispose();
    _altura.dispose();
    _peso.dispose();
    super.dispose();
  }

  /// As medidas são mostradas com uma casa; guardar com a mesma precisão evita
  /// que o valor mude sozinho na próxima edição.
  double _umaCasa(double valor) => (valor * 10).round() / 10;

  Future<void> _salvar() async {
    if (_salvando) return;
    final nome = _nome.text.trim();
    final alturaCm = lerNumero(_altura.text);
    final pesoKg = lerNumero(_peso.text);

    final erroNome = nome.isEmpty ? 'Informe seu nome' : null;
    final erroAltura = alturaValida(alturaCm)
        ? null
        : 'Informe uma altura válida em cm (ex: 175)';
    final erroPeso = pesoValido(pesoKg)
        ? null
        : 'Informe uma massa válida em kg (ex: 70,5)';

    setState(() {
      _erroNome = erroNome;
      _erroAltura = erroAltura;
      _erroPeso = erroPeso;
      _erroSalvar = null;
    });
    if (erroNome != null || erroAltura != null || erroPeso != null) return;

    setState(() => _salvando = true);
    try {
      await widget.autenticacao.atualizarPerfil(
        nome: nome,
        alturaCm: _umaCasa(alturaCm!),
        pesoKg: _umaCasa(pesoKg!),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _salvando = false;
        _erroSalvar = 'Não foi possível salvar. Verifique a conexão.';
      });
      return;
    }
    if (!mounted) return;
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    return SambaPagina(
      cabecalho: const SambaTopo(titulo: 'Editar Perfil'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _Rotulo('Nome'),
          SambaCampo(
            controller: _nome,
            hint: 'Nome',
            icone: Icons.person_outline,
            keyboardType: TextInputType.name,
            textInputAction: TextInputAction.next,
          ),
          if (_erroNome != null) SambaErro(_erroNome!),
          const SizedBox(height: 16),
          const _Rotulo('E-mail'),
          Padding(
            padding: const EdgeInsets.only(left: 16),
            child: Text(
              _email,
              style: const TextStyle(
                color: AppColors.azulEscuro,
                fontSize: 16,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(height: 16),
          const _Rotulo('Altura (cm)'),
          SambaCampo(
            controller: _altura,
            hint: 'Altura em cm',
            icone: Icons.height_rounded,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            textInputAction: TextInputAction.next,
          ),
          if (_erroAltura != null) SambaErro(_erroAltura!),
          const SizedBox(height: 16),
          const _Rotulo('Massa corporal (kg)'),
          SambaCampo(
            controller: _peso,
            hint: 'Massa em kg',
            icone: Icons.monitor_weight_outlined,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _salvar(),
          ),
          if (_erroPeso != null) SambaErro(_erroPeso!),
          const Spacer(),
          const SizedBox(height: 24),
          if (_erroSalvar != null) SambaErro(_erroSalvar!),
          SambaBotao(
            rotulo: 'Salvar alterações',
            rotuloCarregando: 'Salvando...',
            carregando: _salvando,
            onPressed: _salvar,
          ),
          const SizedBox(height: 12),
          SambaBotaoContorno(
            rotulo: 'Cancelar',
            onPressed: _salvando ? null : () => Navigator.pop(context),
          ),
        ],
      ),
    );
  }
}

class _Rotulo extends StatelessWidget {
  const _Rotulo(this.texto);

  final String texto;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 16, bottom: 6),
      child: Text(
        texto,
        style: const TextStyle(
          color: AppColors.cinza,
          fontSize: 14,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}
