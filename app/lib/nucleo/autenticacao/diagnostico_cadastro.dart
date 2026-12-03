import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

const diagnosticoCadastroAtivo =
    kDebugMode && bool.fromEnvironment('SAMBA_DIAGNOSTICO_CADASTRO');

void registrarCadastro(String evento) {
  if (diagnosticoCadastroAtivo) debugPrint('[SAMBA/Auth] $evento');
}

String descreverErroCadastro(Object erro) {
  if (erro is! AuthException) return 'tipo=${erro.runtimeType}';

  // Mensagens do SDK podem incluir URLs, corpos de resposta e dados enviados.
  // Exiba apenas trechos conhecidos. Nunca imprima a exceção original.
  const codigos = {
    'bad_json',
    'captcha_failed',
    'email_address_invalid',
    'email_address_not_authorized',
    'email_exists',
    'email_provider_disabled',
    'invalid_credentials',
    'over_email_send_rate_limit',
    'over_request_rate_limit',
    'signup_disabled',
    'unexpected_failure',
    'user_already_exists',
    'validation_failed',
    'weak_password',
  };
  const mensagens = {
    'invalid api key',
    'no api key found',
    'unable to verify api key',
    'invalid login credentials',
    'email signups are disabled',
    'signup is disabled',
    'user already registered',
    'password should be at least',
    'password is too weak',
    'email rate limit exceeded',
    'error sending confirmation email',
    'database error saving new user',
    'failed to decode error response',
    'received an empty response',
    'failed host lookup',
    'connection refused',
    'connection reset',
    'connection timed out',
    'network is unreachable',
    'certificate_verify_failed',
    'failed to fetch',
    'xmlhttprequest error',
  };
  final codigo = erro.code;
  final status = int.tryParse(erro.statusCode ?? '');
  final texto = erro.message.toLowerCase();
  final mensagem = mensagens.firstWhere(
    texto.contains,
    orElse: () => 'omitida para proteger dados',
  );
  return 'tipo=${erro.runtimeType} '
      'codigo=${codigos.contains(codigo) ? codigo : (codigo == null ? 'ausente' : 'omitido')} '
      'status=${status != null && status >= 100 && status <= 599 ? status : 'ausente'} '
      'mensagem=$mensagem';
}

class ClienteDiagnosticoCadastro extends http.BaseClient {
  ClienteDiagnosticoCadastro(
    this._cliente, {
    this.registrar = registrarCadastro,
  });

  final http.Client _cliente;
  final void Function(String) registrar;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (request.method != 'POST' ||
        !request.url.path.endsWith('/auth/v1/signup')) {
      return _cliente.send(request);
    }
    registrar('HTTP signup iniciado');
    try {
      final resposta = await _cliente.send(request);
      registrar('HTTP signup respondeu status=${resposta.statusCode}');
      return resposta;
    } catch (erro) {
      registrar('HTTP signup sem resposta tipo=${erro.runtimeType}');
      rethrow;
    }
  }

  @override
  void close() => _cliente.close();
}
