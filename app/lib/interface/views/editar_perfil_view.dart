import 'package:flutter/material.dart';

import '../../funcionalidades/perfil/aplicacao/perfil_atleta.dart';
import '../core/app_colors.dart';
import '../core/formatacao.dart';
import '../core/validacoes.dart';
import '../core/widgets/samba_botao.dart';
import '../core/widgets/samba_campo.dart';
import '../core/widgets/samba_pagina.dart';

/// Edição dos dados do perfil. Ao salvar, atualiza o [PerfilAtleta] e volta
/// com `true`; ao cancelar, volta sem alterar nada.
class EditarPerfilView extends StatefulWidget {
  const EditarPerfilView({super.key, required this.perfil});

  final PerfilAtleta perfil;

  @override
  State<EditarPerfilView> createState() => _EditarPerfilViewState();
}

class _EditarPerfilViewState extends State<EditarPerfilView> {
  late final TextEditingController _nome;
  late final TextEditingController _email;
  late final TextEditingController _altura;
  late final TextEditingController _peso;

  String? _erroNome;
  String? _erroEmail;
  String? _erroAltura;
  String? _erroPeso;

  @override
  void initState() {
    super.initState();
    final dados = widget.perfil.dados;
    _nome = TextEditingController(text: dados.nome);
    _email = TextEditingController(text: dados.email);
    _altura = TextEditingController(text: formatarNumeroCurto(dados.alturaCm));
    _peso = TextEditingController(text: formatarNumeroCurto(dados.pesoKg));
  }

  @override
  void dispose() {
    _nome.dispose();
    _email.dispose();
    _altura.dispose();
    _peso.dispose();
    super.dispose();
  }

  /// As medidas são mostradas com uma casa; guardar com a mesma precisão evita
  /// que o valor mude sozinho na próxima edição.
  double _umaCasa(double valor) => (valor * 10).round() / 10;

  void _salvar() {
    final nome = _nome.text.trim();
    final email = _email.text.trim();
    final alturaCm = lerNumero(_altura.text);
    final pesoKg = lerNumero(_peso.text);

    final erroNome = nome.isEmpty ? 'Informe seu nome' : null;
    final erroEmail = emailValido(email) ? null : 'Informe um e-mail válido';
    final erroAltura = alturaValida(alturaCm)
        ? null
        : 'Informe uma altura válida em cm (ex: 175)';
    final erroPeso = pesoValido(pesoKg)
        ? null
        : 'Informe uma massa válida em kg (ex: 70,5)';

    setState(() {
      _erroNome = erroNome;
      _erroEmail = erroEmail;
      _erroAltura = erroAltura;
      _erroPeso = erroPeso;
    });
    if (erroNome != null ||
        erroEmail != null ||
        erroAltura != null ||
        erroPeso != null) {
      return;
    }

    widget.perfil.atualizar(
      DadosAtleta(
        nome: nome,
        email: email,
        alturaCm: _umaCasa(alturaCm!),
        pesoKg: _umaCasa(pesoKg!),
      ),
    );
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
          SambaCampo(
            controller: _email,
            hint: 'E-mail',
            icone: Icons.mail_outline,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
          ),
          if (_erroEmail != null) SambaErro(_erroEmail!),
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
          SambaBotao(rotulo: 'Salvar alterações', onPressed: _salvar),
          const SizedBox(height: 12),
          SambaBotaoContorno(
            rotulo: 'Cancelar',
            onPressed: () => Navigator.pop(context),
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
