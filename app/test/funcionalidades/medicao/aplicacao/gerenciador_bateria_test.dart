import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:samba_app/funcionalidades/medicao/aplicacao/gerenciador_equipamento.dart';

import '../../../interface/equipamento_falso.dart';
import '../../../nucleo/ble/pacotes_bateria.dart';

Future<void> aguardarEntregas() => Future<void>.delayed(Duration.zero);

void main() {
  group('GerenciadorEquipamento: bateria', () {
    late GerenciadorEquipamento gerenciador;

    tearDown(() => gerenciador.dispose());

    /// Procura, conecta e devolve a conexão do equipamento de mentira.
    Future<ConexaoFalsa> conectar(ConectorFalso conector) async {
      gerenciador = GerenciadorEquipamento(conector: conector);
      final encontrados = await gerenciador.procurar();
      await gerenciador.conectar(encontrados.single);
      return conector.conexoes.single;
    }

    test('sem conexão a bateria é nula', () {
      gerenciador = GerenciadorEquipamento(conector: ConectorFalso());
      expect(gerenciador.bateria, isNull);
    });

    test('lê a bateria ao conectar', () async {
      await conectar(ConectorFalso(bateria: pacoteBateria(cargaPct: 62)));

      expect(gerenciador.estado, EstadoConexao.conectado);
      expect(gerenciador.bateria?.cargaPercentual, 62);
      expect(gerenciador.bateria?.tensaoMv, 11800);
    });

    test('atualiza e notifica a cada notificação da bateria', () async {
      final conexao = await conectar(
        ConectorFalso(bateria: pacoteBateria(cargaPct: 62)),
      );
      var notificacoes = 0;
      gerenciador.addListener(() => notificacoes++);

      conexao.notificarBateria(pacoteBateria(cargaPct: 40, tensaoMv: 11200));
      await aguardarEntregas();

      expect(gerenciador.bateria?.cargaPercentual, 40);
      expect(gerenciador.bateria?.tensaoMv, 11200);
      expect(notificacoes, 1);
    });

    test('firmware sem a característica: conecta com bateria nula', () async {
      await conectar(ConectorFalso());

      expect(gerenciador.estado, EstadoConexao.conectado);
      expect(gerenciador.bateria, isNull);
    });

    test('erro ao ler a bateria não impede a conexão', () async {
      await conectar(
        ConectorFalso(erroAoLerBateria: StateError('Falha de leitura.')),
      );

      expect(gerenciador.estado, EstadoConexao.conectado);
      expect(gerenciador.bateria, isNull);
    });

    test('pacote inválido na leitura não impede a conexão', () async {
      await conectar(ConectorFalso(bateria: Uint8List(5)));

      expect(gerenciador.estado, EstadoConexao.conectado);
      expect(gerenciador.bateria, isNull);
    });

    test('o pacote inválido da notificação é descartado', () async {
      final conexao = await conectar(
        ConectorFalso(bateria: pacoteBateria(cargaPct: 62)),
      );
      var notificacoes = 0;
      gerenciador.addListener(() => notificacoes++);

      conexao.notificarBateria(Uint8List(5));
      conexao.notificarBateria(pacoteBateria(versao: 9));
      await aguardarEntregas();

      expect(gerenciador.bateria?.cargaPercentual, 62);
      expect(notificacoes, 0);
    });

    test('a bateria chega depois de um pacote inválido na leitura', () async {
      final conexao = await conectar(ConectorFalso(bateria: Uint8List(5)));

      conexao.notificarBateria(pacoteBateria(cargaPct: 80));
      await aguardarEntregas();

      expect(gerenciador.bateria?.cargaPercentual, 80);
    });

    test('desconectar limpa a bateria', () async {
      await conectar(ConectorFalso(bateria: pacoteBateria()));
      expect(gerenciador.bateria, isNotNull);

      await gerenciador.desconectar();

      expect(gerenciador.bateria, isNull);
    });

    test('a queda da conexão limpa a bateria', () async {
      final conexao = await conectar(ConectorFalso(bateria: pacoteBateria()));

      await conexao.desconectar();
      await aguardarEntregas();

      expect(gerenciador.estado, EstadoConexao.desconectado);
      expect(gerenciador.bateria, isNull);
    });

    test('ao reconectar vale a bateria da nova conexão', () async {
      final conector = ConectorFalso(bateria: pacoteBateria(cargaPct: 62));
      await conectar(conector);
      await gerenciador.desconectar();

      final encontrados = await gerenciador.procurar();
      await gerenciador.conectar(encontrados.single);

      expect(conector.conexoes, hasLength(2));
      expect(gerenciador.bateria?.cargaPercentual, 62);
    });
  });
}
