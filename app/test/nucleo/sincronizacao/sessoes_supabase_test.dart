import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:samba_app/nucleo/sincronizacao/sessoes_supabase.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test(
    'SDK usa somente token da conta, sem sobrescrever objetos existentes',
    () async {
      const usuario = 'conta-a';
      const id = 'c6b14405-696f-4502-89a4-72680bda6722';
      const caminho = '$usuario/$id/amostras-v1.csv.gz';
      final payload = base64Url
          .encode(utf8.encode('{"exp":4102444800}'))
          .replaceAll('=', '');
      final token = 'eyJhbGciOiJIUzI1NiJ9.$payload.c2ln';
      final usuarioJson = {
        'id': usuario,
        'aud': 'authenticated',
        'created_at': '',
      };
      final auth = GoTrueClient(autoRefreshToken: false);
      addTearDown(auth.dispose);
      await auth.recoverSession(
        jsonEncode({
          'access_token': token,
          'refresh_token': 'ficticio',
          'token_type': 'bearer',
          'user': usuarioJson,
        }),
      );
      final pedidos = <String>[];
      final transporte = MockClient((pedido) async {
        expect(pedido.headers['authorization'], 'Bearer $token');
        pedidos.add('${pedido.method} ${pedido.url.path}');
        final rota = pedido.url.path;
        if (rota.startsWith('/rest/v1/')) {
          if (pedido.method == 'POST') {
            expect(pedido.url.queryParameters['on_conflict'], 'usuario_id,id');
            expect(
              pedido.headers['prefer'],
              contains('resolution=ignore-duplicates'),
            );
            return http.Response('', 201, request: pedido);
          }
          expect(pedido.url.queryParameters['usuario_id'], 'eq.$usuario');
          final linha = {'id': id, 'usuario_id': usuario, 'estado': 'completa'};
          final corpo = pedido.url.queryParameters.containsKey('id')
              ? linha
              : [linha];
          return http.Response(
            jsonEncode(corpo),
            200,
            request: pedido,
            headers: {'content-type': 'application/json'},
          );
        }
        if (rota.startsWith('/functions/v1/')) {
          expect(jsonDecode(pedido.body), {'id': id});
          return http.Response(
            jsonEncode({'id': id, 'estado': 'completa'}),
            200,
            request: pedido,
            headers: {'content-type': 'application/json'},
          );
        }
        expect(rota, endsWith(caminho));
        if (pedido.method == 'POST') {
          expect(pedido.headers['x-upsert'], 'false');
          return http.Response(
            '{"message":"Já existe","error":"Duplicate","statusCode":"409"}',
            409,
            request: pedido,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response.bytes([31, 139], 200, request: pedido);
      });
      addTearDown(transporte.close);
      final remoto = SessoesSupabase(
        url: 'https://example.test',
        chave: 'chave-ficticia',
        auth: auth,
        usuario: usuario,
        conferir: () {},
        transporte: transporte,
      );
      addTearDown(remoto.fechar);
      expect(
        (await remoto.registrar({'id': id, 'usuario_id': usuario}))['id'],
        id,
      );
      await remoto.enviar(caminho, Uint8List.fromList([31, 139]));
      await remoto.confirmar(id);
      expect((await remoto.listarCompletas().single)['id'], id);
      expect(await remoto.baixar(caminho), [31, 139]);
      expect(pedidos, hasLength(6));

      await auth.recoverSession(
        jsonEncode({
          'access_token': token,
          'refresh_token': 'ficticio',
          'token_type': 'bearer',
          'user': {...usuarioJson, 'id': 'conta-b'},
        }),
      );
      expect(() => remoto.baixar(caminho), throwsStateError);
      expect(pedidos, hasLength(6));
    },
  );
}
