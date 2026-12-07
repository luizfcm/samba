import 'package:flutter/material.dart';

import 'funcionalidades/medicao/aplicacao/gerenciador_equipamento.dart';
import 'funcionalidades/perfil/aplicacao/perfil_atleta.dart';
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
import 'nucleo/ble/conexao_equipamento_bluetooth.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final gerenciador = GerenciadorEquipamento(
    conector: const ConectorBluetooth(),
  );
  final perfil = PerfilAtleta();
  runApp(AplicativoSamba(gerenciador: gerenciador, perfil: perfil));
}

class AplicativoSamba extends StatelessWidget {
  const AplicativoSamba({
    super.key,
    required this.gerenciador,
    required this.perfil,
  });

  final GerenciadorEquipamento gerenciador;
  final PerfilAtleta perfil;

  @override
  Widget build(BuildContext contexto) {
    return MaterialApp(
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
        '/': (contexto) => const SplashView(),
        '/login': (contexto) => const LoginView(),
        '/home': (contexto) => HomeView(gerenciador: gerenciador),
        '/teste': (contexto) => TesteView(gerenciador: gerenciador),
        '/medicao': (contexto) => MedicaoView(gerenciador: gerenciador),
        '/resultado': (contexto) => const ResultadoView(),
        '/historico': (contexto) => const HistoricoView(),
        '/perfil': (contexto) => PerfilView(perfil: perfil),
        '/criarconta': (contexto) => const CriarContaView(),
        '/esquecisenha': (contexto) => const EsqueciSenhaView(),
      },
    );
  }
}
