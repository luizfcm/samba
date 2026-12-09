import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:samba_app/nucleo/autenticacao/servico_autenticacao.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class GoTrueFalso extends Fake implements GoTrueClient {
  final recuperacoes = <(String, String?)>[];
  final atualizacoes = <UserAttributes>[];

  @override
  Future<void> resetPasswordForEmail(
    String email, {
    String? redirectTo,
    String? captchaToken,
  }) async {
    recuperacoes.add((email, redirectTo));
  }

  @override
  Future<UserResponse> updateUser(
    UserAttributes attributes, {
    String? emailRedirectTo,
  }) async {
    atualizacoes.add(attributes);
    return UserResponse.fromJson(const {});
  }
}

void main() {
  group('AutenticacaoSupabase', () {
    tearDown(() => debugDefaultTargetPlatformOverride = null);

    test('pede a recuperação com o link do app no Android e no iOS', () async {
      for (final plataforma in [TargetPlatform.android, TargetPlatform.iOS]) {
        debugDefaultTargetPlatformOverride = plataforma;
        final auth = GoTrueFalso();

        await AutenticacaoSupabase(auth)
            .enviarRecuperacaoSenha('ana@exemplo.com');

        expect(auth.recuperacoes, [
          ('ana@exemplo.com', 'samba-auth://recuperacao'),
        ], reason: '$plataforma');
      }
    });

    test('pede a recuperação sem link do app nas outras plataformas', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      final auth = GoTrueFalso();

      await AutenticacaoSupabase(auth)
          .enviarRecuperacaoSenha('ana@exemplo.com');

      expect(auth.recuperacoes, [('ana@exemplo.com', null)]);
    });

    test('redefine a senha da conta atual', () async {
      final auth = GoTrueFalso();

      await AutenticacaoSupabase(auth).redefinirSenha('senha-nova');

      expect(auth.atualizacoes.single.toJson(), {'password': 'senha-nova'});
    });
  });
}
