import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:samba_app/nucleo/modelos/amostra_forca.dart';
import 'package:samba_app/nucleo/modelos/destaque_sessao.dart';
import 'package:samba_app/nucleo/persistencia/banco_local.dart';
import 'package:samba_app/nucleo/sincronizacao/amostras_compactadas.dart';
import 'package:samba_app/nucleo/sincronizacao/servico_sincronizacao.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _Remoto implements SessoesRemotas {
  final sessoes = <String, Map<String, Object?>>{};
  final objetos = <String, Uint8List>{};
  final chamadas = <String>[];
  String? falhar;
  void Function()? depoisDoUpload;

  @override
  void conferirConta() {}

  void _chamar(String etapa) {
    chamadas.add(etapa);
    if (falhar == etapa) throw const SocketException('Rede indisponível');
  }

  @override
  Future<Map<String, Object?>> registrar(Map<String, Object?> manifesto) async {
    _chamar('registrar');
    return sessoes.putIfAbsent(
      manifesto['id'] as String,
      () => {...manifesto, 'estado': 'pendente'},
    );
  }

  @override
  Future<void> enviar(String caminho, Uint8List bytes) async {
    _chamar('enviar');
    objetos.putIfAbsent(caminho, () => Uint8List.fromList(bytes));
    depoisDoUpload?.call();
  }

  @override
  Future<void> confirmar(String id) async {
    _chamar('confirmar');
    final sessao = sessoes[id]!;
    final bytes = objetos['${sessao['usuario_id']}/$id/amostras-v1.csv.gz']!;
    await AmostrasCompactadas.recuperar(
      bytes,
      hash: sessao['sha256'] as String,
      tamanho: sessao['tamanho_bytes'] as int,
      total: sessao['total_amostras'] as int,
    );
    sessao['estado'] = 'completa';
    _chamar('resposta');
  }

  @override
  Stream<Map<String, Object?>> listarCompletas() async* {
    _chamar('listar');
    yield* Stream.fromIterable(
      sessoes.values.where((s) => s['estado'] == 'completa'),
    );
  }

  @override
  Future<Uint8List> baixar(String caminho) async {
    _chamar('baixar');
    return objetos[caminho]!;
  }

  @override
  Future<void> fechar() async {}
}

Map<String, Object?> _linha(int i) => {
  'sequencia': i * 2,
  'timestamp_us': i * 1003,
  'forca_n': i.isEven ? -12.3456789012345 : i / 13,
  'status': i % 16,
};

void main() {
  sqfliteFfiInit();

  for (final total in [3, 31500, 92000]) {
    test(
      'CSV gzip preserva inteiramente $total amostras com lacunas',
      () async {
        final linhas = List.generate(total, _linha);
        final arquivo = AmostrasCompactadas.criar(linhas);
        expect(AmostrasCompactadas.criar(linhas).hash, arquivo.hash);
        final restauradas = await AmostrasCompactadas.recuperar(
          arquivo.bytes,
          hash: arquivo.hash,
          tamanho: arquivo.bytes.length,
          total: total,
        );
        expect(restauradas.length, total);
        for (var i = 0; i < total; i++) {
          final a = restauradas[i];
          final l = linhas[i];
          if (a.sequencia != l['sequencia'] ||
              a.timestampUs != l['timestamp_us'] ||
              a.forcaN != l['forca_n'] ||
              a.status != l['status']) {
            fail('Amostra $i divergente.');
          }
        }
      },
    );
  }

  test('rejeita hash e contagem divergentes', () async {
    final arquivo = AmostrasCompactadas.criar([_linha(0)]);
    await expectLater(
      AmostrasCompactadas.recuperar(
        arquivo.bytes,
        hash: 'incorreto',
        tamanho: arquivo.bytes.length,
        total: 1,
      ),
      throwsFormatException,
    );
    await expectLater(
      AmostrasCompactadas.recuperar(
        arquivo.bytes,
        hash: arquivo.hash,
        tamanho: arquivo.bytes.length,
        total: 2,
      ),
      throwsFormatException,
    );
    expect(
      utf8.decode(gzip.decode(arquivo.bytes)),
      contains('sequencia,timestamp_us,forca_n,status'),
    );
  });

  group('sincronização com SQLite temporário', () {
    late Directory pasta;
    late BancoLocal banco;
    late BancoLocal outroDispositivo;
    late String? usuario;
    late _Remoto remoto;
    late ServicoSincronizacao sync;
    final fabrica = databaseFactoryFfiNoIsolate;

    setUp(() async {
      pasta = await Directory.systemTemp.createTemp('samba_sync_');
      usuario = 'conta-a';
      BancoLocal abrir(String nome) => BancoLocal(
        usuarioAtual: () => usuario,
        fabrica: fabrica,
        caminho: p.join(pasta.path, nome),
      );
      banco = abrir('origem.db');
      outroDispositivo = abrir('destino.db');
      remoto = _Remoto();
      sync = ServicoSincronizacao(banco, (_, _) => remoto);
    });

    tearDown(() async {
      await banco.fechar();
      await outroDispositivo.fechar();
      for (final nome in ['origem.db', 'destino.db']) {
        await fabrica.deleteDatabase(p.join(pasta.path, nome));
      }
      await pasta.delete();
    });

    Future<String> salvar(String dono) => banco.salvarSessao(
      usuarioDaMedicao: dono,
      exercicio: 'remada',
      inicioUtc: DateTime.utc(2026, 12, 6, 8, 9, 10, 11, 12),
      frequenciaHz: 997,
      amostras: List.generate(3, (i) => AmostraForca.deLinha(_linha(i))),
      destaque: const DestaqueSessao(versao: 1, picoForcaN: 31.5),
    );

    test(
      'envia e recupera mantendo UUID, métricas, data, estado e amostras',
      () async {
        final id = await salvar('conta-a');
        final estados = <EstadoSincronizacao>[];
        expect(
          await sync.sincronizar(aoMudar: (_, estado) => estados.add(estado)),
          (enviados: 1, recuperados: 0, falhas: 0),
        );
        expect(estados, [
          EstadoSincronizacao.sincronizando,
          EstadoSincronizacao.sincronizado,
        ]);
        final restaurar = ServicoSincronizacao(
          outroDispositivo,
          (_, _) => remoto,
        );
        expect(await restaurar.sincronizar(), (
          enviados: 0,
          recuperados: 1,
          falhas: 0,
        ));
        expect(
          await outroDispositivo.buscarSessao(id),
          await banco.buscarSessao(id),
        );
        expect(
          await outroDispositivo.listarAmostrasDaSessao(id),
          await banco.listarAmostrasDaSessao(id),
        );
        expect(await outroDispositivo.listarPendentes('conta-a'), isEmpty);
        expect(await restaurar.sincronizar(), (
          enviados: 0,
          recuperados: 0,
          falhas: 0,
        ));
        expect(remoto.objetos.keys, ['conta-a/$id/amostras-v1.csv.gz']);
      },
    );

    for (final etapa in ['registrar', 'enviar', 'confirmar', 'resposta']) {
      test(
        'preserva o SQLite após falha em $etapa e retoma sem duplicação',
        () async {
          final id = await salvar('conta-a');
          final antes = await banco.buscarSessao(id);
          remoto.falhar = etapa;
          final estados = <EstadoSincronizacao>[];
          final falhou = await sync.sincronizar(
            recuperar: false,
            aoMudar: (_, estado) => estados.add(estado),
          );
          expect(falhou.falhas, 1);
          expect(estados.last, EstadoSincronizacao.falha);
          expect(await banco.buscarSessao(id), antes);
          expect(await banco.contarAmostras(id), 3);
          remoto.falhar = null;
          expect(await sync.sincronizar(), (
            enviados: 1,
            recuperados: 0,
            falhas: 0,
          ));
          expect((await banco.buscarSessao(id))?['sincronizado'], 1);
          expect(remoto.sessoes, hasLength(1));
          expect(remoto.objetos, hasLength(1));
          if (etapa == 'resposta') {
            expect(remoto.chamadas.where((e) => e == 'enviar'), hasLength(1));
          }
        },
      );
    }

    test(
      'recusa arquivo corrompido e preserva destino sem sessão parcial',
      () async {
        final id = await salvar('conta-a');
        await sync.sincronizar();
        remoto.objetos['conta-a/$id/amostras-v1.csv.gz']![0] ^= 0xff;
        final restaurar = ServicoSincronizacao(
          outroDispositivo,
          (_, _) => remoto,
        );
        expect(await restaurar.sincronizar(), (
          enviados: 0,
          recuperados: 0,
          falhas: 1,
        ));
        expect(await outroDispositivo.buscarSessao(id), isNull);
        expect(await banco.contarAmostras(id), 3);
      },
    );

    test(
      'não sobrescreve um objeto pendente com conteúdo divergente',
      () async {
        final id = await salvar('conta-a');
        remoto.falhar = 'confirmar';
        await sync.sincronizar(recuperar: false);
        final caminho = 'conta-a/$id/amostras-v1.csv.gz';
        final existente = remoto.objetos[caminho]!;
        existente[0] ^= 0xff;
        final corrompido = existente[0];
        remoto.falhar = null;

        expect((await sync.sincronizar(recuperar: false)).falhas, 1);
        expect(remoto.objetos[caminho]![0], corrompido);
        expect(remoto.sessoes[id]?['estado'], 'pendente');
        expect((await banco.buscarSessao(id))?['sincronizado'], 0);
        expect(await banco.contarAmostras(id), 3);
      },
    );

    for (final novaConta in ['conta-b', null]) {
      test(
        'interrompe após upload quando conta muda para $novaConta',
        () async {
          final id = await salvar('conta-a');
          remoto.depoisDoUpload = () => usuario = novaConta;
          await expectLater(sync.sincronizar(), throwsStateError);
          expect(remoto.chamadas, ['registrar', 'enviar']);
          usuario = 'conta-a';
          expect((await banco.buscarSessao(id))?['sincronizado'], 0);
          expect(await banco.contarAmostras(id), 3);
        },
      );
    }

    test(
      'não seleciona sessão de outra conta e rejeita listagem remota alheia',
      () async {
        final id = await salvar('conta-a');
        usuario = 'conta-b';
        expect((await sync.sincronizar()).enviados, 0);
        expect(remoto.chamadas, ['listar']);
        usuario = 'conta-a';
        await sync.sincronizar();
        usuario = 'conta-b';
        remoto.chamadas.clear();
        final resultado = await sync.sincronizar();
        expect(resultado.recuperados, 0);
        expect(resultado.falhas, 1);
        expect(remoto.chamadas, ['listar']);
        expect(await banco.buscarSessao(id), isNull);
      },
    );

    test('restauração não substitui sessão local existente', () async {
      final id = await salvar('conta-a');
      await sync.sincronizar();
      final inserida = await outroDispositivo.restaurarSessao(
        id: id,
        usuario: 'conta-a',
        exercicio: 'terra',
        inicioUtc: DateTime.utc(2026),
        frequenciaHz: 123,
        amostras: [AmostraForca.deLinha(_linha(0))],
        destaque: null,
      );
      expect(inserida, isTrue);
      final antes = (await outroDispositivo.buscarSessao(id))!;
      final restaurar = ServicoSincronizacao(
        outroDispositivo,
        (_, _) => remoto,
      );
      expect((await restaurar.sincronizar()).recuperados, 0);
      expect(await outroDispositivo.buscarSessao(id), antes);
      expect(await outroDispositivo.contarAmostras(id), 1);
    });
  });
}
