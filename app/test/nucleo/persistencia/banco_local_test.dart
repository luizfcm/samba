import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path/path.dart' as p;
import 'package:samba_app/funcionalidades/historico/aplicacao/historico_sessoes.dart';
import 'package:samba_app/funcionalidades/medicao/aplicacao/resumo_sessao.dart';
import 'package:samba_app/funcionalidades/medicao/dominio/exercicio.dart';
import 'package:samba_app/funcionalidades/medicao/dominio/sessao_medicao.dart';
import 'package:samba_app/nucleo/aquisicao/series_simuladas.dart';
import 'package:samba_app/nucleo/modelos/amostra_forca.dart';
import 'package:samba_app/nucleo/modelos/destaque_sessao.dart';
import 'package:samba_app/nucleo/persistencia/banco_local.dart';
import 'package:samba_app/nucleo/sincronizacao/teste_supabase.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _amostra = AmostraForca(
  sequencia: 0,
  timestampUs: 0,
  forcaN: 15,
  status: 0,
);

Future<String> _gravar(BancoLocal banco, String usuario, {int dia = 1}) =>
    banco.salvarSessao(
      usuarioDaMedicao: usuario,
      exercicio: 'remada',
      inicioUtc: DateTime.utc(2026, 12, dia),
      frequenciaHz: 1000,
      amostras: [_amostra],
      destaque: const DestaqueSessao(versao: versaoMetricasAtual),
    );

void main() {
  sqfliteFfiInit();
  final fabrica = databaseFactoryFfiNoIsolate;
  late Directory pasta;
  late String caminho;
  late BancoLocal banco;
  late String? usuario;
  late String? Function() lerUsuario;

  setUp(() async {
    pasta = await Directory.systemTemp.createTemp('samba_sqlite_teste_');
    caminho = p.join(pasta.path, 'samba_local.db');
    usuario = 'conta-a';
    lerUsuario = () => usuario;
    banco = BancoLocal(
      usuarioAtual: () => lerUsuario(),
      fabrica: fabrica,
      caminho: caminho,
    );
  });

  tearDown(() async {
    await banco.fechar();
    await fabrica.deleteDatabase(caminho);
    await pasta.delete();
  });

  test('migra v1 para v3, removendo somente os treinos de teste', () async {
    final anterior = await fabrica.openDatabase(
      caminho,
      options: OpenDatabaseOptions(
        version: 1,
        onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
        onCreate: (db, _) async {
          await db.execute('''
            CREATE TABLE sessoes (
              id TEXT PRIMARY KEY, exercicio TEXT NOT NULL,
              inicio_utc TEXT NOT NULL, frequencia_hz INTEGER NOT NULL,
              total_amostras INTEGER NOT NULL,
              sincronizado INTEGER NOT NULL DEFAULT 0
            )
          ''');
          await db.execute('''
            CREATE TABLE amostras (
              sessao_id TEXT NOT NULL, sequencia INTEGER NOT NULL,
              timestamp_us INTEGER NOT NULL, forca_n REAL NOT NULL,
              status INTEGER NOT NULL,
              PRIMARY KEY (sessao_id, sequencia),
              FOREIGN KEY (sessao_id) REFERENCES sessoes(id) ON DELETE CASCADE
            )
          ''');
          await db.execute('CREATE TABLE preferencias (valor TEXT)');
        },
      ),
    );
    await anterior.execute(
      "INSERT INTO sessoes VALUES ('teste', 'remada', '2026-12-01', 1000, 1, 0)",
    );
    await anterior.execute("INSERT INTO amostras VALUES ('teste', 0, 0, 5, 0)");
    await anterior.execute("INSERT INTO preferencias VALUES ('preservado')");
    await anterior.close();

    expect(await banco.listarSessoes(), isEmpty);
    final v3 = await fabrica.openDatabase(caminho);
    expect(await v3.getVersion(), 3);
    expect(await v3.query('sessoes'), isEmpty);
    expect(await v3.query('amostras'), isEmpty);
    expect(await v3.query('preferencias'), [
      {'valor': 'preservado'},
    ]);
    final colunas = await v3.rawQuery('PRAGMA table_info(sessoes)');
    final dono = colunas.singleWhere((c) => c['name'] == 'usuario_id');
    expect(dono['type'], 'TEXT');
    expect(dono['notnull'], 1);
    final indice = await v3.rawQuery(
      'PRAGMA index_info(sessoes_usuario_inicio)',
    );
    expect(indice.map((c) => c['name']), ['usuario_id', 'inicio_utc']);
    await expectLater(
      v3.execute("INSERT INTO amostras VALUES ('orfa', 0, 0, 5, 0)"),
      throwsA(isA<DatabaseException>()),
    );

    final id = await _gravar(banco, 'conta-a');
    await banco.fechar();
    expect((await banco.buscarSessao(id))?['usuario_id'], 'conta-a');
    expect(await banco.contarAmostras(id), 1);
  });

  test(
    'migração v2 preserva todos os registros e calcula pendentes só no detalhe',
    () async {
      final v2 = await fabrica.openDatabase(
        caminho,
        options: OpenDatabaseOptions(
          version: 2,
          onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
          onCreate: (db, _) async {
            await db.execute('''
              CREATE TABLE sessoes (
                id TEXT PRIMARY KEY, usuario_id TEXT NOT NULL,
                exercicio TEXT NOT NULL, inicio_utc TEXT NOT NULL,
                frequencia_hz INTEGER NOT NULL, total_amostras INTEGER NOT NULL,
                sincronizado INTEGER NOT NULL DEFAULT 0
              )
            ''');
            await db.execute('''
              CREATE INDEX sessoes_usuario_inicio
                ON sessoes (usuario_id, inicio_utc DESC)
            ''');
            await db.execute('''
              CREATE TABLE amostras (
                sessao_id TEXT NOT NULL, sequencia INTEGER NOT NULL,
                timestamp_us INTEGER NOT NULL, forca_n REAL NOT NULL,
                status INTEGER NOT NULL,
                PRIMARY KEY (sessao_id, sequencia),
                FOREIGN KEY (sessao_id) REFERENCES sessoes(id) ON DELETE CASCADE
              )
            ''');
          },
        ),
      );
      await v2.execute('''
        INSERT INTO sessoes VALUES
          ('a', 'conta-a', 'remada', '2026-12-01T00:00:00.000Z', 1000, 2, 1),
          ('b', 'conta-b', 'extensora', '2026-12-01T00:00:00.000Z', 1000, 1, 0)
      ''');
      await v2.execute('''
        INSERT INTO amostras VALUES ('a', 0, 0, 15.5, 0),
          ('a', 2, 2000, 72.25, 3), ('b', 0, 0, 42, 0)
      ''');
      final sessoesOriginais = await v2.query('sessoes', orderBy: 'id');
      final amostrasOriginais = await v2.query(
        'amostras',
        orderBy: 'sessao_id, sequencia',
      );
      await v2.close();

      expect((await listarHistorico(banco)).single.destaque, isNull);
      final v3 = await fabrica.openDatabase(caminho);
      expect(await v3.getVersion(), 3);
      expect(await v3.query('sessoes', orderBy: 'id'), [
        for (final sessao in sessoesOriginais)
          {
            ...sessao,
            'pico_forca_n': null,
            'melhor_altura_m': null,
            'versao_metricas': null,
          },
      ]);
      expect(
        await v3.query('amostras', orderBy: 'sessao_id, sequencia'),
        amostrasOriginais,
      );
      expect(await v3.rawQuery('PRAGMA foreign_key_check'), isEmpty);
      await expectLater(carregarSessao(banco, 'b'), throwsStateError);

      final detalhe = await carregarSessao(banco, 'a');
      final salvo = (await listarHistorico(banco)).single.destaque;
      expect(salvo?.picoForcaN, 72.25);
      expect(formatarDestaque(salvo), valorDestaque(resumirSessao(detalhe)));
      expect((await banco.buscarSessao('a'))?['sincronizado'], 1);
      usuario = 'conta-b';
      expect((await listarHistorico(banco)).single.destaque, isNull);
      await carregarSessao(banco, 'b');
      final semMetrica = (await listarHistorico(banco)).single.destaque;
      expect(semMetrica?.versao, versaoMetricasAtual);
      expect(semMetrica?.picoForcaN, isNull);
      expect(semMetrica?.melhorAlturaM, isNull);
    },
  );

  test(
    'instala v3 e preserva destaques de todos os exercícios na reabertura',
    () async {
      final casos = [
        (Exercicio.remada, [10.0, 145.0], '145 N'),
        (Exercicio.extensora, [20.0, 310.0], '310 N'),
        (Exercicio.salto, gerarSerieSalto(saltos: 1, ruidoN: 0), '19,6 cm'),
        (Exercicio.salto, [0.0, 1.0], '—'),
        (Exercicio.remada, [42.0], '—'),
        (Exercicio.terra, [1.0, 300.0], '—'),
      ];
      final esperados = <String, String>{};
      for (final (exercicio, forcas, esperado) in casos) {
        final sessao = SessaoMedicao(exercicio: exercicio);
        for (var i = 0; i < forcas.length; i++) {
          sessao.adicionarAmostra(
            AmostraForca(
              sequencia: i,
              timestampUs: i * 1000,
              forcaN: forcas[i],
              status: 0,
            ),
          );
        }
        final resumo = resumirSessao(sessao);
        expect(valorDestaque(resumo), esperado);
        final id = await banco.salvarSessao(
          usuarioDaMedicao: 'conta-a',
          exercicio: exercicio.name,
          inicioUtc: sessao.inicio,
          frequenciaHz: 1000,
          amostras: sessao.amostras,
          destaque: destaqueDoResumo(resumo),
        );
        esperados[id] = esperado;
        final linha = await banco.buscarSessao(id);
        expect(linha?['versao_metricas'], versaoMetricasAtual);
        if (esperado == '—') {
          expect(linha?['pico_forca_n'], isNull);
          expect(linha?['melhor_altura_m'], isNull);
        } else if (exercicio == Exercicio.salto) {
          expect(linha?['melhor_altura_m'], closeTo(0.1962, 0.001));
          expect(linha?['pico_forca_n'], isNull);
        } else {
          expect(linha?['pico_forca_n'], forcas.last);
          expect(linha?['melhor_altura_m'], isNull);
        }
      }
      expect(await (await fabrica.openDatabase(caminho)).getVersion(), 3);
      await banco.fechar();
      expect({
        for (final item in await listarHistorico(banco))
          item.id: formatarDestaque(item.destaque),
      }, esperados);

      usuario = 'conta-b';
      final b = await _gravar(banco, 'conta-b');
      expect((await listarHistorico(banco)).single.id, b);
      for (final id in esperados.keys) {
        expect(await banco.buscarSessao(id), isNull);
      }
    },
  );

  test(
    'isola listas, detalhes e amostras por conta, inclusive por ID',
    () async {
      final a = await _gravar(banco, 'conta-a');
      usuario = 'conta-b';
      final b = await _gravar(banco, 'conta-b', dia: 2);
      for (final (conta, proprio, alheio) in [
        ('conta-a', a, b),
        ('conta-b', b, a),
      ]) {
        usuario = conta;
        expect((await banco.listarSessoes()).map((s) => s['id']), [proprio]);
        expect((await listarHistorico(banco)).map((s) => s.id), [proprio]);
        expect(
          (await carregarSessao(banco, proprio)).amostras.single.forcaN,
          15,
        );
        expect(await banco.buscarSessao(alheio), isNull);
        await expectLater(carregarSessao(banco, alheio), throwsStateError);
        expect(await banco.listarAmostrasDaSessao(alheio), isEmpty);
        expect(await banco.contarAmostras(alheio), 0);
      }
    },
  );

  test(
    'bloqueia operações sem conta e salvamento após troca de conta',
    () async {
      final id = await _gravar(banco, 'conta-a');
      usuario = null;
      await expectLater(banco.listarSessoes(), throwsStateError);
      await expectLater(listarHistorico(banco), throwsStateError);
      await expectLater(banco.buscarSessao(id), throwsStateError);
      await expectLater(carregarSessao(banco, id), throwsStateError);
      await expectLater(banco.listarAmostrasDaSessao(id), throwsStateError);
      await expectLater(banco.contarAmostras(id), throwsStateError);
      await expectLater(_gravar(banco, 'conta-a'), throwsStateError);
      usuario = 'conta-b';
      await expectLater(_gravar(banco, 'conta-a'), throwsStateError);
      expect(await banco.listarSessoes(), isEmpty);
    },
  );

  test(
    'rejeita leitura e reverte escrita se a conta muda durante o await',
    () async {
      await _gravar(banco, 'conta-a');
      final leitura = banco.listarSessoes();
      usuario = 'conta-b';
      await expectLater(leitura, throwsStateError);
      usuario = 'conta-a';
      var verificacoes = 0;
      lerUsuario = () {
        // A terceira conferência ocorre depois de executar o batch.
        if (++verificacoes == 3) usuario = 'conta-b';
        return usuario;
      };
      await expectLater(_gravar(banco, 'conta-a', dia: 2), throwsStateError);
      expect(await banco.listarSessoes(), isEmpty);
      usuario = 'conta-a';
      expect(await banco.listarSessoes(), hasLength(1));
      final db = await fabrica.openDatabase(caminho);
      expect(await db.query('amostras'), hasLength(1));
    },
  );

  test(
    'envio experimental usa só a sessão própria e não confirma após troca',
    () async {
      final a = await _gravar(banco, 'conta-a');
      usuario = 'conta-b';
      await _gravar(banco, 'conta-b', dia: 2);
      usuario = 'conta-a';
      final pedidos = <String>[];
      var trocarNoEnvio = false;
      final supabase = SupabaseClient(
        'https://example.test',
        'chave-ficticia',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
        httpClient: MockClient((request) async {
          pedidos.add(request.method);
          expect(request.url.path, '/rest/v1/sessoes_teste');
          expect(request.headers['authorization'], 'Bearer ${_tokenTeste()}');
          if (request.method == 'POST') {
            final enviado = jsonDecode(request.body) as Map<String, dynamic>;
            expect(enviado['id'], a);
            expect(enviado['usuario_id'], 'conta-a');
            if (trocarNoEnvio) usuario = 'conta-b';
            return http.Response('', 201, request: request);
          }
          expect(request.url.queryParameters['usuario_id'], 'eq.conta-a');
          return http.Response(
            '{"id":"$a","exercicio":"remada","total_amostras":1}',
            200,
            request: request,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
      addTearDown(supabase.dispose);
      await supabase.auth.recoverSession(
        jsonEncode({
          'access_token': _tokenTeste(),
          'token_type': 'bearer',
          'refresh_token': 'refresh-ficticio',
          'user': {'id': 'conta-a', 'aud': 'authenticated', 'created_at': ''},
        }),
      );
      expect(
        await TesteSupabase.enviarUltimaSessao(banco, supabase),
        contains('remada'),
      );
      expect(pedidos, ['POST', 'GET']);
      trocarNoEnvio = true;
      await expectLater(
        TesteSupabase.enviarUltimaSessao(banco, supabase),
        throwsStateError,
      );
      usuario = null;
      await expectLater(
        TesteSupabase.enviarUltimaSessao(banco, supabase),
        throwsStateError,
      );
      expect(pedidos, ['POST', 'GET', 'POST']);
    },
  );
}

String _tokenTeste() {
  final payload = base64Url
      .encode(utf8.encode('{"exp":4102444800}'))
      .replaceAll('=', '');
  return 'eyJhbGciOiJIUzI1NiJ9.$payload.c2ln';
}
