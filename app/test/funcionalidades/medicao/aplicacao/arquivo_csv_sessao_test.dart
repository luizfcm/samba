import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as caminho;
import 'package:samba_app/funcionalidades/medicao/aplicacao/arquivo_csv_sessao.dart';
import 'package:samba_app/funcionalidades/medicao/aplicacao/csv_sessao.dart';
import 'package:samba_app/funcionalidades/medicao/dominio/exercicio.dart';
import 'package:samba_app/funcionalidades/medicao/dominio/sessao_medicao.dart';
import 'package:samba_app/nucleo/modelos/amostra_forca.dart';

SessaoMedicao criarSessao({int amostras = 0}) {
  final sessao = SessaoMedicao(
    exercicio: Exercicio.extensora,
    inicio: DateTime.utc(2026, 11, 22, 9, 5, 7),
  );
  for (var indice = 0; indice < amostras; indice++) {
    sessao.adicionarAmostra(
      AmostraForca(
        sequencia: indice,
        timestampUs: indice * 1000,
        forcaN: indice * 1.5,
        status: 0,
      ),
    );
  }
  return sessao;
}

void main() {
  group('gravarCsvSessao', () {
    late Directory pasta;

    setUp(() async {
      pasta = await Directory.systemTemp.createTemp('samba_csv_');
      addTearDown(() => pasta.delete(recursive: true));
    });

    test('grava na pasta com o exercício e o início no nome', () async {
      final caminhoArquivo = await gravarCsvSessao(criarSessao(), pasta);

      expect(caminho.dirname(caminhoArquivo), pasta.path);
      expect(
        caminho.basename(caminhoArquivo),
        'samba_extensora_2026-11-22_09-05-07.csv',
      );
      expect(
        caminho.basename(caminhoArquivo),
        matches(RegExp(r'^[A-Za-z0-9_.-]+$')),
      );
    });

    test('grava o csv da sessão', () async {
      final sessao = criarSessao(amostras: 3);

      final caminhoArquivo = await gravarCsvSessao(sessao, pasta);

      expect(await File(caminhoArquivo).readAsString(), gerarCsvSessao(sessao));
      expect(await File(caminhoArquivo).readAsLines(), hasLength(4));
    });

    test('grava só o cabeçalho de uma sessão vazia', () async {
      final caminhoArquivo = await gravarCsvSessao(criarSessao(), pasta);

      expect(
        await File(caminhoArquivo).readAsString(),
        'sequencia,timestamp_us,forca_n,status\n',
      );
    });

    test('não compartilha o CSV se a conta muda durante a geração', () async {
      String? usuario = 'conta-a';
      var conferencias = 0;
      var compartilhou = false;

      await expectLater(
        exportarCsvAutorizado(
          sessao: criarSessao(amostras: 3),
          conferirConta: () {
            // A quarta conferência ocorre depois de o arquivo ser gerado.
            if (++conferencias == 4) usuario = null;
            if (usuario != 'conta-a') throw StateError('Conta mudou');
          },
          pastaTemporaria: () async => pasta,
          compartilhar: (_) async => compartilhou = true,
        ),
        throwsStateError,
      );
      expect(compartilhou, isFalse);
      expect(await pasta.list().toList(), isEmpty);
    });
  });
}
