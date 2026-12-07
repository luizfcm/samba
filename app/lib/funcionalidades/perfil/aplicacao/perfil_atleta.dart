import 'package:flutter/foundation.dart';

@immutable
class DadosAtleta {
  const DadosAtleta({
    required this.nome,
    required this.email,
    required this.alturaCm,
    required this.pesoKg,
  });

  static const exemplo = DadosAtleta(
    nome: 'Atleta SAMBA',
    email: 'atleta@exemplo.com',
    alturaCm: 178,
    pesoKg: 75,
  );

  final String nome;
  final String email;
  final double alturaCm;
  final double pesoKg;

  @override
  bool operator ==(Object other) =>
      other is DadosAtleta &&
      other.nome == nome &&
      other.email == email &&
      other.alturaCm == alturaCm &&
      other.pesoKg == pesoKg;

  @override
  int get hashCode => Object.hash(nome, email, alturaCm, pesoKg);
}

class PerfilAtleta extends ChangeNotifier {
  PerfilAtleta({this._dados = DadosAtleta.exemplo});

  DadosAtleta _dados;

  DadosAtleta get dados => _dados;

  /// Não notifica se os dados não mudaram.
  void atualizar(DadosAtleta novos) {
    if (novos == _dados) return;
    _dados = novos;
    notifyListeners();
  }
}
