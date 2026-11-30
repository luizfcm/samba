/// Máscaras do byte de flags da característica Bateria.
abstract final class BitsBateria {
  static const int inaOk = 1 << 0;
  static const int socPelaTensao = 1 << 1;
  static const int fraca = 1 << 2;
  static const int critica = 1 << 3;
  static const int semBateria = 1 << 4;
  static const int estouro = 1 << 5;
}
