import 'dart:typed_data';

// Pacote da característica Bateria montado como o firmware o monta
// (`montaBateria`, 13 bytes em little-endian):
//   versão 1, flags 0x01 (INA226 ok), 11,800 V, 150 mA, 1,770 W,
//   carga 62 %, autonomia de 95 min e 340 mAh consumidos.
const bateriaFirmware = '01 01 18 2e dc 05 ea 06 3e 5f 00 54 01';

const bitInaOk = 1 << 0;
const bitSocPelaTensao = 1 << 1;
const bitFraca = 1 << 2;
const bitCritica = 1 << 3;
const bitSemBateria = 1 << 4;
const bitEstouro = 1 << 5;

/// Monta o pacote byte a byte, igual ao `montaBateria` do firmware, sem usar o
/// decodificador do app. [cargaPct] 255 e [autonomiaMin] 65535 são os valores
/// de "desconhecido".
Uint8List pacoteBateria({
  int versao = 1,
  int flags = bitInaOk,
  int tensaoMv = 11800,
  int correnteDmA = 1500,
  int potenciaMw = 1770,
  int cargaPct = 62,
  int autonomiaMin = 95,
  int consumidoMah = 340,
}) {
  int baixo(int valor) => valor & 0xFF;
  int alto(int valor) => (valor >> 8) & 0xFF;
  return Uint8List.fromList([
    versao,
    flags,
    baixo(tensaoMv),
    alto(tensaoMv),
    baixo(correnteDmA),
    alto(correnteDmA),
    baixo(potenciaMw),
    alto(potenciaMw),
    cargaPct,
    baixo(autonomiaMin),
    alto(autonomiaMin),
    baixo(consumidoMah),
    alto(consumidoMah),
  ]);
}
