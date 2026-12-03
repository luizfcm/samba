import 'dart:async';

import 'package:flutter/material.dart';

class SplashView extends StatefulWidget {
  const SplashView({super.key, required this.aoConcluir});

  final VoidCallback aoConcluir;

  @override
  State<SplashView> createState() => _SplashViewState();
}

class _SplashViewState extends State<SplashView> {
  late final Timer _temporizador;

  @override
  void initState() {
    super.initState();
    _temporizador = Timer(
      const Duration(seconds: 2),
      () => widget.aoConcluir(),
    );
  }

  @override
  void dispose() {
    _temporizador.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Image(
              image: AssetImage('assets/logobranca.png'),
              width: 190,
              semanticLabel: 'Logotipo SAMBA',
            ),
            SizedBox(height: 20),
            CircularProgressIndicator(),
          ],
        ),
      ),
    );
  }
}
