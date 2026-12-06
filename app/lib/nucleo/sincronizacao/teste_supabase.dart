import 'package:supabase_flutter/supabase_flutter.dart';

import '../persistencia/banco_local.dart';

class TesteSupabase {
  static Future<String> enviarUltimaSessao(
    BancoLocal banco,
    SupabaseClient supabase,
  ) async {
    final usuario = banco.exigirUsuario();

    final sessoes = await banco.listarSessoes();
    banco.exigirUsuario(esperado: usuario);

    if (sessoes.isEmpty) {
      throw StateError('Nenhuma sessão local encontrada.');
    }

    final sessao = sessoes.first;
    final id = sessao['id'] as String;
    final conta = supabase.auth.currentSession;
    if (conta == null || conta.user.id != usuario || conta.user.isAnonymous) {
      throw StateError('A sessão de autenticação mudou.');
    }

    // Fixa o token da conta proprietária mesmo se o cliente trocar de sessão
    // enquanto a chamada HTTP estiver em andamento.
    final tabela = supabase
        .from('sessoes_teste')
        .setHeader('Authorization', 'Bearer ${conta.accessToken}');

    // Envia somente os metadados da sessão.
    await tabela.upsert({
      'id': id,
      'usuario_id': sessao['usuario_id'],
      'exercicio': sessao['exercicio'],
      'inicio_utc': sessao['inicio_utc'],
      'frequencia_hz': sessao['frequencia_hz'],
      'total_amostras': sessao['total_amostras'],
    }, onConflict: 'id');
    banco.exigirUsuario(esperado: usuario);

    // Confirma consultando o registro na nuvem.
    final resultado = await tabela
        .select('id, exercicio, total_amostras')
        .eq('id', id)
        .eq('usuario_id', usuario)
        .single();
    banco.exigirUsuario(esperado: usuario);

    return 'Sessão confirmada no Supabase!\n'
        'Exercício: ${resultado['exercicio']}\n'
        'Amostras informadas: ${resultado['total_amostras']}';
  }
}
