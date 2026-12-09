final RegExp _formatoEmail = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

bool emailValido(String email) => _formatoEmail.hasMatch(email.trim());

const int tamanhoMinimoSenha = 6;

/// Mesmas regras e mensagens da senha do cadastro; nulo quando vale.
String? erroNovaSenha(String senha, String confirmacao) {
  if (senha.isEmpty || confirmacao.isEmpty) return 'Preencha os dois campos';
  if (senha.length < tamanhoMinimoSenha) {
    return 'A senha deve ter pelo menos $tamanhoMinimoSenha caracteres';
  }
  if (senha != confirmacao) return 'As senhas não são iguais';
  return null;
}

const double alturaMinimaCm = 100;
const double alturaMaximaCm = 250;
const double pesoMinimoKg = 20;
const double pesoMaximoKg = 300;

double? lerNumero(String texto) =>
    double.tryParse(texto.trim().replaceAll(',', '.'));

bool _entre(double? valor, double minimo, double maximo) =>
    valor != null && valor >= minimo && valor <= maximo;

bool alturaValida(double? alturaCm) =>
    _entre(alturaCm, alturaMinimaCm, alturaMaximaCm);

bool pesoValido(double? pesoKg) => _entre(pesoKg, pesoMinimoKg, pesoMaximoKg);
