import 'dart:async';

/// Texto em português para mostrar na tela quando uma operação com o
/// equipamento falha. Os erros do gerenciador e do controlador já trazem a
/// mensagem pronta; os demais, como os do Bluetooth, ganham um texto genérico
/// com o detalhe original no fim.
String descreverErro(Object erro) => switch (erro) {
  StateError(:final message) => message,
  FormatException(:final message) => message,
  TimeoutException(message: final mensagem?) => mensagem,
  TimeoutException() => 'O equipamento demorou demais para responder.',
  _ => 'Falha na comunicação com o equipamento: $erro',
};
