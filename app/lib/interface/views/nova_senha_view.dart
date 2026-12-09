import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../nucleo/autenticacao/servico_autenticacao.dart';
import '../core/app_colors.dart';
import '../core/validacoes.dart';
import '../core/widgets/samba_botao.dart';
import '../core/widgets/samba_campo.dart';
import '../core/widgets/samba_pagina.dart';

/// Aberta pelo link de recuperação, já com a sessão da conta; [aoConcluir]
/// segue para a Home depois que a senha nova foi salva.
class NovaSenhaView extends StatefulWidget {
  const NovaSenhaView({
    super.key,
    required this.autenticacao,
    required this.aoConcluir,
  });

  final ServicoAutenticacao autenticacao;
  final VoidCallback aoConcluir;

  @override
  State<NovaSenhaView> createState() => _NovaSenhaViewState();
}

class _NovaSenhaViewState extends State<NovaSenhaView> {
  final _senhaController = TextEditingController();
  final _confirmarController = TextEditingController();
  bool _ocultarSenha = true;
  bool _salvando = false;
  bool _salva = false;
  String? _erro;

  @override
  void dispose() {
    _senhaController.dispose();
    _confirmarController.dispose();
    super.dispose();
  }

  Future<void> _salvar() async {
    if (_salvando) return;
    final senha = _senhaController.text;
    final erro = erroNovaSenha(senha, _confirmarController.text);
    setState(() => _erro = erro);
    if (erro != null) return;

    setState(() => _salvando = true);
    try {
      await widget.autenticacao.redefinirSenha(senha);
    } on AuthException catch (erro) {
      _mostrarErro(switch (erro.code) {
        'same_password' => 'A nova senha precisa ser diferente da anterior.',
        'weak_password' => 'Escolha uma senha mais forte.',
        _ => 'Não foi possível salvar a nova senha. Tente novamente.',
      });
      return;
    } catch (_) {
      _mostrarErro(
        'Não foi possível salvar a nova senha. Verifique a conexão.',
      );
      return;
    }
    if (mounted) {
      setState(() {
        _salvando = false;
        _salva = true;
      });
    }
  }

  /// Desiste da recuperação: sem a conta, o app volta ao login.
  Future<void> _sair() async {
    try {
      await widget.autenticacao.sair();
    } catch (_) {
      _mostrarErro('Não foi possível sair. Tente novamente.');
    }
  }

  void _mostrarErro(String mensagem) {
    if (!mounted) return;
    setState(() {
      _salvando = false;
      _erro = mensagem;
    });
  }

  @override
  Widget build(BuildContext context) {
    return SambaPagina(
      cabecalho: const SambaTopo(titulo: 'Nova senha', mostrarVoltar: false),
      child: _salva ? _confirmacao() : _formulario(),
    );
  }

  Widget _formulario() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Crie uma nova senha para entrar na sua conta.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 16, color: AppColors.cinza),
        ),
        const SizedBox(height: 24),
        SambaCampo(
          controller: _senhaController,
          hint: 'Nova senha',
          icone: Icons.lock_outline,
          obscureText: _ocultarSenha,
          textInputAction: TextInputAction.next,
          autofillHints: const [AutofillHints.newPassword],
          sufixo: SambaBotaoVerSenha(
            oculta: _ocultarSenha,
            onPressed: () => setState(() => _ocultarSenha = !_ocultarSenha),
          ),
        ),
        const SizedBox(height: 14),
        SambaCampo(
          controller: _confirmarController,
          hint: 'Confirmar nova senha',
          icone: Icons.lock_outline,
          obscureText: _ocultarSenha,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _salvar(),
        ),
        if (_erro != null) SambaErro(_erro!),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: _salvando ? null : _sair,
            style: TextButton.styleFrom(
              foregroundColor: AppColors.azulEscuro,
              minimumSize: const Size(48, 48),
            ),
            child: const Text(
              'Sair',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
            ),
          ),
        ),
        const Spacer(),
        const SizedBox(height: 24),
        SambaBotao(
          rotulo: 'Salvar senha',
          rotuloCarregando: 'Salvando...',
          carregando: _salvando,
          onPressed: _salvar,
        ),
      ],
    );
  }

  Widget _confirmacao() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 16),
        const Icon(
          Icons.check_circle_outline,
          size: 64,
          color: AppColors.azulEscuro,
        ),
        const SizedBox(height: 20),
        const Text(
          'Senha alterada',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w500,
            color: AppColors.azulEscuro,
          ),
        ),
        const SizedBox(height: 12),
        const Text(
          'Use a nova senha nos próximos acessos.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 16, color: AppColors.cinza),
        ),
        const Spacer(),
        const SizedBox(height: 24),
        SambaBotao(rotulo: 'Continuar', onPressed: widget.aoConcluir),
      ],
    );
  }
}
