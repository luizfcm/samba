import 'package:flutter_test/flutter_test.dart';
import 'package:samba_app/funcionalidades/perfil/aplicacao/perfil_atleta.dart';

void main() {
  const ana = DadosAtleta(
    nome: 'Ana',
    email: 'ana@exemplo.com',
    alturaCm: 175,
    pesoKg: 70.5,
  );

  group('DadosAtleta', () {
    test('é igual quando todos os campos são iguais', () {
      const igual = DadosAtleta(
        nome: 'Ana',
        email: 'ana@exemplo.com',
        alturaCm: 175,
        pesoKg: 70.5,
      );

      expect(igual, ana);
      expect(igual.hashCode, ana.hashCode);
    });

    test('é diferente quando qualquer campo muda', () {
      expect(
        DadosAtleta(
          nome: 'Bia',
          email: ana.email,
          alturaCm: ana.alturaCm,
          pesoKg: ana.pesoKg,
        ),
        isNot(ana),
      );
      expect(
        DadosAtleta(
          nome: ana.nome,
          email: ana.email,
          alturaCm: ana.alturaCm,
          pesoKg: 71,
        ),
        isNot(ana),
      );
    });
  });

  group('PerfilAtleta', () {
    test('começa com os dados de exemplo', () {
      expect(PerfilAtleta().dados, DadosAtleta.exemplo);
    });

    test('atualizar troca os dados e notifica uma vez', () {
      final perfil = PerfilAtleta();
      var notificacoes = 0;
      perfil.addListener(() => notificacoes++);

      perfil.atualizar(ana);

      expect(perfil.dados, ana);
      expect(notificacoes, 1);
    });

    test('não notifica quando os dados não mudam', () {
      final perfil = PerfilAtleta(dados: ana);
      var notificacoes = 0;
      perfil.addListener(() => notificacoes++);

      perfil.atualizar(
        const DadosAtleta(
          nome: 'Ana',
          email: 'ana@exemplo.com',
          alturaCm: 175,
          pesoKg: 70.5,
        ),
      );

      expect(notificacoes, 0);
    });
  });
}
