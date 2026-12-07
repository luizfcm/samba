import 'dart:math' as math;

import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../modelos/amostra_forca.dart';
import '../modelos/destaque_sessao.dart';

class BancoLocal {
  BancoLocal({required this.usuarioAtual, this._fabrica, this._caminho});

  final String? Function() usuarioAtual;
  final DatabaseFactory? _fabrica;
  final String? _caminho;
  Future<Database>? _banco;

  String exigirUsuario({String? esperado}) {
    final usuario = usuarioAtual();
    if (usuario == null || usuario.trim().isEmpty) {
      throw StateError('Entre na sua conta para acessar os treinos.');
    }
    if (esperado != null && esperado != usuario) {
      throw StateError('A conta mudou durante a operação.');
    }
    return usuario;
  }

  Future<Database> _abrir() => _banco ??= _abrirBanco();

  Future<Database> _abrirBanco() async {
    try {
      final fabrica = _fabrica ?? databaseFactory;
      final caminho =
          _caminho ?? join(await fabrica.getDatabasesPath(), 'samba_local.db');
      return await fabrica.openDatabase(
        caminho,
        options: OpenDatabaseOptions(
          version: 3,
          onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
          onCreate: (db, _) => _criarTabelas(db),
          onUpgrade: (db, anterior, _) async {
            if (anterior == 1) {
              await db.execute('DROP TABLE amostras');
              await db.execute('DROP TABLE sessoes');
              await _criarTabelas(db);
            } else if (anterior == 2) {
              await db.execute(
                'ALTER TABLE sessoes ADD COLUMN pico_forca_n REAL',
              );
              await db.execute(
                'ALTER TABLE sessoes ADD COLUMN melhor_altura_m REAL',
              );
              await db.execute(
                'ALTER TABLE sessoes ADD COLUMN versao_metricas INTEGER',
              );
            }
          },
        ),
      );
    } catch (_) {
      _banco = null;
      rethrow;
    }
  }

  Future<void> fechar() async {
    final banco = _banco;
    if (banco == null) return;
    await (await banco).close();
    _banco = null;
  }

  static Future<void> _criarTabelas(Database db) async {
    await db.execute('''
          CREATE TABLE sessoes (
            id TEXT PRIMARY KEY,
            usuario_id TEXT NOT NULL,
            exercicio TEXT NOT NULL,
            inicio_utc TEXT NOT NULL,
            frequencia_hz INTEGER NOT NULL,
            total_amostras INTEGER NOT NULL,
            sincronizado INTEGER NOT NULL DEFAULT 0,
            pico_forca_n REAL,
            melhor_altura_m REAL,
            versao_metricas INTEGER
          )
        ''');

    await db.execute('''
          CREATE INDEX sessoes_usuario_inicio
          ON sessoes (usuario_id, inicio_utc DESC)
        ''');
    await db.execute('''
          CREATE TABLE amostras (
            sessao_id TEXT NOT NULL,
            sequencia INTEGER NOT NULL,
            timestamp_us INTEGER NOT NULL,
            forca_n REAL NOT NULL,
            status INTEGER NOT NULL,

            PRIMARY KEY (sessao_id, sequencia),

            FOREIGN KEY (sessao_id)
              REFERENCES sessoes(id)
              ON DELETE CASCADE
          )
        ''');
  }

  // Salva uma sessão e todas as suas amostras.
  Future<String> salvarSessao({
    required String usuarioDaMedicao,
    required String exercicio,
    required DateTime inicioUtc,
    required int frequenciaHz,
    required List<AmostraForca> amostras,
    required DestaqueSessao destaque,
  }) async {
    final id = const Uuid().v4();
    await _inserirSessao(
      id: id,
      usuarioDaMedicao: usuarioDaMedicao,
      exercicio: exercicio,
      inicioUtc: inicioUtc,
      frequenciaHz: frequenciaHz,
      amostras: amostras,
      destaque: destaque,
      restaurando: false,
    );
    return id;
  }

  Future<bool> restaurarSessao({
    required String id,
    required String usuario,
    required String exercicio,
    required DateTime inicioUtc,
    required int frequenciaHz,
    required List<AmostraForca> amostras,
    required DestaqueSessao? destaque,
  }) => _inserirSessao(
    id: id,
    usuarioDaMedicao: usuario,
    exercicio: exercicio,
    inicioUtc: inicioUtc,
    frequenciaHz: frequenciaHz,
    amostras: amostras,
    destaque: destaque,
    restaurando: true,
  );

  Future<bool> _inserirSessao({
    required String id,
    required String usuarioDaMedicao,
    required String exercicio,
    required DateTime inicioUtc,
    required int frequenciaHz,
    required List<AmostraForca> amostras,
    required DestaqueSessao? destaque,
    required bool restaurando,
  }) async {
    final usuario = exigirUsuario(esperado: usuarioDaMedicao);
    if (amostras.isEmpty) {
      throw ArgumentError('A sessão não possui amostras.');
    }

    final db = await _abrir();
    final inserida = await db.transaction((txn) async {
      exigirUsuario(esperado: usuario);
      if (restaurando) {
        final existe = await txn.query(
          'sessoes',
          columns: ['id'],
          where: 'id = ?',
          whereArgs: [id],
          limit: 1,
        );
        exigirUsuario(esperado: usuario);
        if (existe.isNotEmpty) return false;
      }
      // Primeiro, salva os dados gerais da sessão.
      await txn.insert('sessoes', {
        'id': id,
        'usuario_id': usuario,
        'exercicio': exercicio,
        'inicio_utc': inicioUtc.toUtc().toIso8601String(),
        'frequencia_hz': frequenciaHz,
        'total_amostras': amostras.length,
        'sincronizado': restaurando ? 1 : 0,
        ...?destaque?.paraLinha(),
      });

      // Salva as amostras em lotes de até 500.
      const tamanhoLote = 500;

      for (var inicio = 0; inicio < amostras.length; inicio += tamanhoLote) {
        final fim = math.min(inicio + tamanhoLote, amostras.length);

        final lote = txn.batch();

        for (var i = inicio; i < fim; i++) {
          final amostra = amostras[i];

          lote.insert('amostras', {
            'sessao_id': id,
            'sequencia': amostra.sequencia,
            'timestamp_us': amostra.timestampUs,
            'forca_n': amostra.forcaN,
            'status': amostra.status,
          });
        }

        await lote.commit(noResult: true);
        exigirUsuario(esperado: usuario);
      }
      return true;
    });

    exigirUsuario(esperado: usuario);
    return inserida;
  }

  Future<List<Map<String, Object?>>> listarPendentes(String usuario) =>
      _consultar(
        (db, dono) => db.query(
          'sessoes',
          where: 'usuario_id = ? AND sincronizado = 0',
          whereArgs: [dono],
          orderBy: 'inicio_utc ASC',
        ),
        esperado: usuario,
      );

  Future<void> confirmarSincronizacao(String id, String usuario) async {
    exigirUsuario(esperado: usuario);
    final db = await _abrir();
    await db.transaction((txn) async {
      exigirUsuario(esperado: usuario);
      await txn.update(
        'sessoes',
        {'sincronizado': 1},
        where: 'id = ? AND usuario_id = ?',
        whereArgs: [id, usuario],
      );
      exigirUsuario(esperado: usuario);
    });
  }

  // Lista as sessões salvas.
  Future<List<Map<String, Object?>>> listarSessoes() => _consultar(
    (db, usuario) => db.query(
      'sessoes',
      where: 'usuario_id = ?',
      whereArgs: [usuario],
      orderBy: 'inicio_utc DESC',
    ),
  );

  Future<void> preencherDestaquePendente({
    required String sessaoId,
    required String usuarioDaSessao,
    required DestaqueSessao destaque,
  }) async {
    final usuario = exigirUsuario(esperado: usuarioDaSessao);
    final db = await _abrir();
    await db.transaction((txn) async {
      exigirUsuario(esperado: usuario);
      await txn.update(
        'sessoes',
        destaque.paraLinha(),
        where: 'id = ? AND usuario_id = ? AND versao_metricas IS NULL',
        whereArgs: [sessaoId, usuario],
      );
      exigirUsuario(esperado: usuario);
    });
  }

  Future<Map<String, Object?>?> buscarSessao(String sessaoId) async {
    final sessoes = await _consultar(
      (db, usuario) => db.query(
        'sessoes',
        where: 'id = ? AND usuario_id = ?',
        whereArgs: [sessaoId, usuario],
        limit: 1,
      ),
    );
    return sessoes.firstOrNull;
  }

  // Confere quantas amostras foram realmente armazenadas.
  Future<int> contarAmostras(String sessaoId) async {
    final resultado = await _consultar(
      (db, usuario) => db.rawQuery(
        '''
        SELECT COUNT(*) FROM amostras a
        JOIN sessoes s ON s.id = a.sessao_id
        WHERE a.sessao_id = ? AND s.usuario_id = ?
      ''',
        [sessaoId, usuario],
      ),
    );

    return Sqflite.firstIntValue(resultado) ?? 0;
  }

  // Consulta todas as amostras de uma sessão.
  Future<List<Map<String, Object?>>> listarAmostrasDaSessao(String sessaoId) =>
      _consultar(
        (db, usuario) => db.rawQuery(
          '''
    SELECT a.* FROM amostras a
    JOIN sessoes s ON s.id = a.sessao_id
    WHERE a.sessao_id = ? AND s.usuario_id = ?
    ORDER BY a.sequencia ASC
  ''',
          [sessaoId, usuario],
        ),
      );

  Future<T> _consultar<T>(
    Future<T> Function(Database db, String usuario) consultar, {
    String? esperado,
  }) async {
    final usuario = exigirUsuario(esperado: esperado);
    final db = await _abrir();
    exigirUsuario(esperado: usuario);
    final resultado = await consultar(db, usuario);
    exigirUsuario(esperado: usuario);
    return resultado;
  }
}
