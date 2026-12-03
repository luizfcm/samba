import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:samba_app/nucleo/autenticacao/diagnostico_cadastro.dart';
import 'package:samba_app/nucleo/autenticacao/servico_autenticacao.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('preserva o diagnóstico conhecido sem imprimir dados da mensagem', () {
    final descricao = descreverErroCadastro(
      const AuthApiException(
        'Invalid API key: sb_publishable_exemplo, atleta@example.test',
        statusCode: '401',
      ),
    );

    expect(descricao, contains('tipo=AuthApiException'));
    expect(descricao, contains('status=401'));
    expect(descricao, contains('mensagem=invalid api key'));
    expect(descricao, isNot(contains('sb_publishable_exemplo')));
    expect(descricao, isNot(contains('atleta@example.test')));
    expect(
      descreverErroCadastro(const AuthException('segredo', code: 'segredo')),
      isNot(contains('segredo')),
    );
  });

  test('distingue resposta HTTP de falha no transporte do cadastro', () async {
    final eventos = <String>[];
    var falhar = false;
    final cliente = ClienteDiagnosticoCadastro(
      MockClient((_) async {
        if (falhar) throw http.ClientException('mensagem sensível');
        return http.Response('corpo sensível', 401);
      }),
      registrar: eventos.add,
    );
    addTearDown(cliente.close);
    final signup = Uri.parse(
      'https://example.test/auth/v1/signup?teste=privado',
    );
    await cliente.post(signup, body: 'dados sensíveis');
    falhar = true;
    await expectLater(
      cliente.post(signup),
      throwsA(isA<http.ClientException>()),
    );

    expect(eventos, [
      'HTTP signup iniciado',
      'HTTP signup respondeu status=401',
      'HTTP signup iniciado',
      'HTTP signup sem resposta tipo=ClientException',
    ]);
  });

  test('signUp do SDK chega ao transporte instrumentado', () async {
    final eventos = <String>[];
    final cliente = ClienteDiagnosticoCadastro(
      MockClient((request) async {
        expect(request.url.path, '/auth/v1/signup');
        return http.Response(
          '{"message":"Invalid API key"}',
          401,
          headers: {'content-type': 'application/json'},
        );
      }),
      registrar: eventos.add,
    );
    final supabase = SupabaseClient(
      'https://example.test',
      'chave-de-teste',
      httpClient: cliente,
      authOptions: const AuthClientOptions(
        autoRefreshToken: false,
        authFlowType: AuthFlowType.implicit,
      ),
    );
    addTearDown(supabase.dispose);
    addTearDown(cliente.close);
    await expectLater(
      AutenticacaoSupabase(supabase.auth).cadastrar(
        email: 'atleta@example.test',
        senha: 'senha-de-teste',
        dadosAtleta: {},
      ),
      throwsA(isA<AuthApiException>()),
    );
    expect(eventos, [
      'HTTP signup iniciado',
      'HTTP signup respondeu status=401',
    ]);
  });
}
