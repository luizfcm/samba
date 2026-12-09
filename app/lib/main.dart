import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'funcionalidades/historico/aplicacao/historico_sessoes.dart';
import 'funcionalidades/medicao/aplicacao/gerenciador_equipamento.dart';
import 'interface/core/app_colors.dart';
import 'interface/views/criarconta_view.dart';
import 'interface/views/esquecisenha_view.dart';
import 'interface/views/historico_view.dart';
import 'interface/views/home_view.dart';
import 'interface/views/login_view.dart';
import 'interface/views/medicao_view.dart';
import 'interface/views/nova_senha_view.dart';
import 'interface/views/perfil_view.dart';
import 'interface/views/resultado_view.dart';
import 'interface/views/splash_view.dart';
import 'interface/views/teste_view.dart';
import 'nucleo/autenticacao/peso_da_conta.dart';
import 'nucleo/autenticacao/servico_autenticacao.dart';
import 'nucleo/ble/conexao_equipamento_bluetooth.dart';
import 'nucleo/persistencia/banco_local.dart';
import 'nucleo/sincronizacao/servico_sincronizacao.dart';
import 'nucleo/sincronizacao/sessoes_supabase.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  const url = String.fromEnvironment('SUPABASE_URL');
  const chave = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
  if (url.isEmpty || chave.isEmpty) {
    runApp(
      const MaterialApp(
        home: Scaffold(
          body: Center(
            child: Text(
              'Configure SUPABASE_URL e SUPABASE_PUBLISHABLE_KEY '
              'para iniciar o SAMBA.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ),
    );
    return;
  }
  await Supabase.initialize(url: url, publishableKey: chave, debug: false);
  // Um único gerenciador para o app inteiro: as telas não falam com o
  // Bluetooth, só com ele.
  final gerenciador = GerenciadorEquipamento(
    conector: const ConectorBluetooth(),
  );
  runApp(
    AplicativoSamba(
      gerenciador: gerenciador,
      autenticacao: AutenticacaoSupabase(Supabase.instance.client.auth),
      abrirSessoesRemotas: (usuario, conferir) => SessoesSupabase(
        url: url,
        chave: chave,
        auth: Supabase.instance.client.auth,
        usuario: usuario,
        conferir: conferir,
      ),
    ),
  );
}

class AplicativoSamba extends StatefulWidget {
  const AplicativoSamba({
    super.key,
    required this.gerenciador,
    required this.autenticacao,
    this.inicioAutenticado,
    this.abrirSessoesRemotas,
  });

  final GerenciadorEquipamento gerenciador;
  final ServicoAutenticacao autenticacao;
  final Widget Function(BancoLocal banco)? inicioAutenticado;
  final SessoesRemotas Function(String, void Function())? abrirSessoesRemotas;

  @override
  State<AplicativoSamba> createState() => _AplicativoSambaState();
}

class _AplicativoSambaState extends State<AplicativoSamba> {
  late final _banco = BancoLocal(
    usuarioAtual: () => widget.autenticacao.usuarioAtual?.id,
  );
  late final _sincronizacao = switch (widget.abrirSessoesRemotas) {
    final abrir? => ServicoSincronizacao(_banco, abrir),
    null => null,
  };
  bool _splashConcluida = false;

  /// O link de recuperação já entra na conta; até a senha nova ser salva, o
  /// app mostra só a tela de nova senha.
  bool _recuperacaoPendente = false;
  late final StreamSubscription<AuthState> _mudancas;

  @override
  void initState() {
    super.initState();
    _mudancas = widget.autenticacao.mudancas.listen((estado) {
      setState(() {
        switch (estado.event) {
          case AuthChangeEvent.passwordRecovery:
            _recuperacaoPendente = true;
          case AuthChangeEvent.signedOut:
            _recuperacaoPendente = false;
          default:
        }
      });
    });
  }

  @override
  void dispose() {
    _mudancas.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext contexto) {
    final autenticacao = widget.autenticacao;
    final gerenciador = widget.gerenciador;
    final usuario = autenticacao.usuarioAtual;
    final recuperando = _recuperacaoPendente && usuario != null;
    Widget login(BuildContext _) => LoginView(autenticacao: autenticacao);
    Widget novaSenha(BuildContext _) => NovaSenhaView(
      autenticacao: autenticacao,
      aoConcluir: () => setState(() => _recuperacaoPendente = false),
    );
    Widget home(BuildContext _) =>
        widget.inicioAutenticado?.call(_banco) ??
        HomeView(gerenciador: gerenciador);
    WidgetBuilder proteger(WidgetBuilder tela) => (contexto) {
      if (!_splashConcluida || autenticacao.usuarioAtual == null) {
        return login(contexto);
      }
      if (_recuperacaoPendente) return novaSenha(contexto);
      return tela(contexto);
    };

    Widget inicial(BuildContext contexto) {
      if (!_splashConcluida) {
        return SplashView(
          aoConcluir: () => setState(() => _splashConcluida = true),
        );
      }
      if (autenticacao.usuarioAtual == null) return login(contexto);
      return _recuperacaoPendente ? novaSenha(contexto) : home(contexto);
    }

    return MaterialApp(
      // Uma troca de conta, ou o começo e o fim de uma recuperação de senha,
      // descarta as rotas abertas e volta à rota inicial.
      key: ValueKey((_splashConcluida, usuario?.id, recuperando)),
      title: 'SAMBA',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: AppColors.azulEscuro,
        primaryColor: AppColors.verdeLimao,
        colorScheme: const ColorScheme.dark(
          primary: AppColors.verdeLimao,
          secondary: AppColors.verdeAgua,
          surface: AppColors.azul,
        ),
      ),
      initialRoute: '/',
      routes: {
        '/': inicial,
        '/home': proteger(home),
        '/teste': proteger((_) => TesteView(gerenciador: gerenciador)),
        '/medicao': proteger(
          (_) => MedicaoView(
            gerenciador: gerenciador,
            usuarioAtual: _banco.usuarioAtual,
          ),
        ),
        '/resultado': proteger(
          (_) => ResultadoView(
            banco: _banco,
            massaCorporalKg: pesoDaConta(
              autenticacao.usuarioAtual?.userMetadata,
            ),
          ),
        ),
        '/historico': proteger(
          (_) => HistoricoView(
            carregar: () => listarHistorico(_banco),
            abrirSessao: (id) => carregarSessao(_banco, id),
            usuarioAtual: _banco.usuarioAtual,
            sincronizacao: _sincronizacao,
          ),
        ),
        '/perfil': proteger((_) => PerfilView(autenticacao: autenticacao)),
        '/criarconta': (_) => CriarContaView(autenticacao: autenticacao),
        '/esquecisenha': (_) => EsqueciSenhaView(autenticacao: autenticacao),
      },
    );
  }
}
