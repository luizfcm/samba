import 'package:flutter/material.dart';

import '../app_colors.dart';

/// Resposta do diálogo da força-alvo.
class RespostaAlvo {
  const RespostaAlvo(this.valorN);
  const RespostaAlvo.remover() : valorN = null;

  final double? valorN;
}

/// Mostra um diálogo para definir a força-alvo. Retorna a força-alvo em newtons
Future<RespostaAlvo?> mostrarDialogoAlvo(
  BuildContext context, {
  double? alvoAtual,
}) {
  return showDialog<RespostaAlvo>(
    context: context,
    builder: (contexto) => _DialogoAlvo(alvoAtual: alvoAtual),
  );
}

class _DialogoAlvo extends StatefulWidget {
  const _DialogoAlvo({required this.alvoAtual});

  final double? alvoAtual;

  @override
  State<_DialogoAlvo> createState() => _DialogoAlvoState();
}

class _DialogoAlvoState extends State<_DialogoAlvo> {
  late final TextEditingController _campo = TextEditingController(
    text: widget.alvoAtual == null ? '' : widget.alvoAtual!.round().toString(),
  );
  String? _erro;

  @override
  void dispose() {
    _campo.dispose();
    super.dispose();
  }

  void _definir() {
    final valor = double.tryParse(_campo.text.replaceAll(',', '.'));
    if (valor == null || valor <= 0) {
      setState(() => _erro = 'Informe um valor maior que zero');
      return;
    }
    Navigator.pop(context, RespostaAlvo(valor));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Força-alvo'),
      content: TextField(
        controller: _campo,
        autofocus: true,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _definir(),
        // O tema escuro do app deixaria o número quase branco sobre o fundo
        // branco do diálogo.
        style: const TextStyle(
          color: AppColors.azulEscuro,
          fontSize: 20,
          fontWeight: FontWeight.bold,
        ),
        cursorColor: AppColors.azulEscuro,
        decoration: InputDecoration(
          labelText: 'Alvo em newtons',
          labelStyle: const TextStyle(color: AppColors.cinza),
          floatingLabelStyle: const TextStyle(color: AppColors.azulEscuro),
          suffixText: 'N',
          suffixStyle: const TextStyle(
            color: AppColors.azulEscuro,
            fontSize: 16,
            fontWeight: FontWeight.bold,
          ),
          errorText: _erro,
        ),
      ),
      actions: [
        if (widget.alvoAtual != null)
          TextButton(
            onPressed: () =>
                Navigator.pop(context, const RespostaAlvo.remover()),
            child: const Text('Remover'),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        TextButton(onPressed: _definir, child: const Text('Definir')),
      ],
    );
  }
}
