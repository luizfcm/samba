import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'funcionalidades/medicao/aplicacao/gerenciador_equipamento.dart';
import 'interface/core/app_colors.dart';
import 'interface/views/historico_view.dart';
import 'interface/views/home_view.dart';
import 'interface/views/login_view.dart';
import 'interface/views/medicao_view.dart';
import 'interface/views/perfil_view.dart';
import 'interface/views/resultado_view.dart';
import 'interface/views/splash_view.dart';
import 'interface/views/teste_view.dart';
import 'interface/views/criarconta_view.dart';
import 'interface/views/esquecisenha_view.dart';
import 'nucleo/autenticacao/servico_autenticacao.dart';
import 'nucleo/autenticacao/diagnostico_cadastro.dart';
import 'nucleo/ble/conexao_equipamento_bluetooth.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  const url = String.fromEnvironment('SUPABASE_URL');
  const chave = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
  if (diagnosticoCadastroAtivo) {
    final destino = Uri.tryParse(url);
    registrarCadastro(
      'Configuração: urlPresente=${url.isNotEmpty} '
      'urlHttpsComHost=${destino?.scheme == 'https' && destino!.hasAuthority && destino.host.isNotEmpty} '
      'chavePresente=${chave.isNotEmpty} '
      'prefixoPublishable=${chave.startsWith('sb_publishable_')} '
      'espacosExternos=${url != url.trim() || chave != chave.trim()}',
    );
  }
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
  await Supabase.initialize(
    url: url,
    publishableKey: chave,
    httpClient: diagnosticoCadastroAtivo
        ? ClienteDiagnosticoCadastro(http.Client())
        : null,
    debug: diagnosticoCadastroAtivo ? false : null,
  );
  registrarCadastro('Supabase inicializado');
  // Um único gerenciador para o app inteiro: as telas não falam com o
  // Bluetooth, só com ele.
  final gerenciador = GerenciadorEquipamento(
    conector: const ConectorBluetooth(),
  );
  runApp(
    AplicativoSamba(
      gerenciador: gerenciador,
      autenticacao: AutenticacaoSupabase(Supabase.instance.client.auth),
    ),
  );
}

class AplicativoSamba extends StatefulWidget {
  const AplicativoSamba({
    super.key,
    required this.gerenciador,
    required this.autenticacao,
  });

  final GerenciadorEquipamento gerenciador;
  final ServicoAutenticacao autenticacao;

  @override
  State<AplicativoSamba> createState() => _AplicativoSambaState();
}

class _AplicativoSambaState extends State<AplicativoSamba> {
  bool _splashConcluida = false;

  @override
  Widget build(BuildContext contexto) => StreamBuilder<AuthState>(
    stream: widget.autenticacao.mudancas,
    builder: (context, _) => _aplicativo(),
  );

  Widget _aplicativo() {
    final autenticacao = widget.autenticacao;
    final gerenciador = widget.gerenciador;
    final usuario = autenticacao.usuarioAtual;
    Widget login(BuildContext _) => LoginView(autenticacao: autenticacao);
    Widget home(BuildContext _) => HomeView(gerenciador: gerenciador);
    WidgetBuilder proteger(WidgetBuilder tela) => (contexto) {
      if (!_splashConcluida || autenticacao.usuarioAtual == null) {
        return login(contexto);
      }
      return tela(contexto);
    };

    Widget inicial(BuildContext contexto) {
      if (!_splashConcluida) {
        return SplashView(
          aoConcluir: () => setState(() => _splashConcluida = true),
        );
      }
      return autenticacao.usuarioAtual != null
          ? home(contexto)
          : login(contexto);
    }

    return MaterialApp(
      // Uma troca de conta precisa descartar as rotas da sessão anterior.
      key: ValueKey((_splashConcluida, usuario?.id)),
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
        '/medicao': proteger((_) => MedicaoView(gerenciador: gerenciador)),
        '/resultado': proteger((_) => const ResultadoView()),
        '/historico': proteger((_) => const HistoricoView()),
        '/perfil': proteger((_) {
          final conta = autenticacao.usuarioAtual!;
          final dados = conta.userMetadata;
          final nome = dados?['nome'];
          final altura = dados?['altura_cm'];
          final peso = dados?['peso_kg'];
          return PerfilView(
            nome: nome is String ? nome : 'Atleta SAMBA',
            email: conta.email ?? 'E-mail indisponível',
            alturaCm: altura is num && altura.isFinite
                ? altura.toDouble()
                : null,
            pesoKg: peso is num && peso.isFinite ? peso.toDouble() : null,
            aoSair: autenticacao.sair,
          );
        }),
        '/criarconta': (_) => CriarContaView(autenticacao: autenticacao),
        '/esquecisenha': (contexto) => const EsqueciSenhaView(),
      },
    );
  }
}
