# Protocolo BLE versão 2

Versão 2 do protocolo entre o dispositivo SAMBA e o aplicativo: pacote de medição em lote, serviço GATT, comandos e característica de estado. O pacote de medição tem o valor 2 no primeiro byte.

## Aquisição

O firmware do ESP32-S3 lê o ADC ADS1220 a 1200 SPS nominais, cerca de 1165 medidos na placa. A calibração e a tara são feitas no firmware, que guarda o fator e o deslocamento de calibração em NVS. Fora do modo bruto, o pacote transporta a força já convertida em milinewtons, com tração positiva e compressão negativa.

### Calibração

A força é calculada a partir das contagens do ADC:

```text
força_mN = (contagens − deslocamento) × fator
```

O firmware arredonda o resultado para o inteiro mais próximo antes de enviá-lo em `force_mN`. O deslocamento é expresso em contagens do ADC e o fator em mN por contagem. SET_CALIBRACAO grava os dois valores; TARE grava as contagens atuais como novo deslocamento e mantém o fator.

O sinal do fator define a convenção de tração positiva: ele é positivo quando tracionar a célula aumenta as contagens e negativo quando as diminui. Sem calibração, o fator nominal já sai com esse sinal. Uma calibração com massa conhecida precisa do sentido da carga, tração (massa pendurada) ou compressão (massa sobre a plataforma), para gravar o fator com o sinal certo; um fator único vale para os dois sentidos.

## Formato binário

Cada pacote reúne N amostras consecutivas: um cabeçalho de 16 bytes seguido de N blocos de 6 bytes, num total de `16 + 6 × N` bytes. Os campos multibyte usam little-endian.

| Offset | Bytes | Campo no formato | Tipo |
|---:|---:|---|---|
| 0 | 1 | version | uint8 |
| 1 | 1 | count | uint8 |
| 2 | 2 | status | uint16 |
| 4 | 4 | sequence | uint32 |
| 8 | 8 | timestamp_us | uint64 |

O bloco da amostra `i`, de 0 a N − 1, começa no offset `16 + 6 × i`:

| Offset no bloco | Bytes | Campo no formato | Tipo |
|---:|---:|---|---|
| 0 | 4 | force_mN | int32 |
| 4 | 2 | delta_us | uint16 |

`count` é a quantidade N de amostras. `sequence` e `timestamp_us` pertencem à primeira amostra; a amostra `i` tem sequência `sequence + i`. `delta_us` é o intervalo em microssegundos desde a amostra anterior do mesmo pacote: vale 0 na primeira amostra e é maior que zero nas seguintes, de modo que `timestamp[i] = timestamp[i − 1] + delta_us[i]`. O intervalo entre amostras consecutivas fica limitado a 65 535 µs. Cada pacote traz o timestamp absoluto da sua primeira amostra, sem depender do pacote anterior.

`status` vale para todas as amostras do pacote. O timestamp é relativo ao relógio do dispositivo, em microssegundos; não é uma data de calendário. A força é expressa em milinewtons, preservando valores negativos.

### Dimensionamento

O pacote leva até 20 amostras: `16 + 6 × 20 = 136` bytes. O firmware envia um pacote incompleto quando ele fica 60 ms sem completar, quando o status muda, quando há amostra perdida, quando o MTU não comporta 20 amostras e no fim da aquisição, depois do STOP. Com os 3 bytes do cabeçalho ATT da notificação, o MTU mínimo é 139; o firmware pede MTU 247, e o aplicativo deve pedir MTU 247 e prioridade alta de conexão antes do START. Com cerca de 1165 amostras por segundo, são cerca de 58 pacotes por segundo.

### Bits de status

| Bit | Significado |
|---:|---|
| 0 | Saturação: o valor absoluto das contagens chega a 8 388 000 |
| 1 | Tara em andamento |
| 2 | Sem calibração: ligado enquanto a calibração for a nominal |
| 3 | Erro no ADC: registradores errados, DRDY parado por mais de 100 ms, 250 leituras iguais seguidas ou AVDD abaixo de 4,5 V |
| 4 | Modo bruto: `force_mN` carrega contagens do ADC em vez de mN |
| 5 | Aquisição em andamento ou fila ainda sendo entregue: liga após START e desliga só depois do último pacote |
| 6–15 | Reservados |

O AVDD só é medido no START e a cada 2 s com a aquisição parada.

## Serviço GATT

| Elemento | UUID | Propriedades |
|---|---|---|
| Serviço SAMBA | `1d770001-fc8b-4e8e-aa34-c86e1b9eeaf5` | — |
| Medição | `1d770002-fc8b-4e8e-aa34-c86e1b9eeaf5` | Notify |
| Controle | `1d770003-fc8b-4e8e-aa34-c86e1b9eeaf5` | Write |
| Estado | `1d770004-fc8b-4e8e-aa34-c86e1b9eeaf5` | Read, Notify |
| Bateria | `1d770005-fc8b-4e8e-aa34-c86e1b9eeaf5` | Read, Notify |

O equipamento se anuncia com o nome `SAMBA` e o UUID do serviço. A característica Medição notifica os pacotes descritos acima. Uma desconexão faz o firmware parar a aquisição sozinho.

## Comandos

Os comandos são escritos na característica Controle. O primeiro byte é o opcode, seguido dos parâmetros em little-endian.

| Opcode | Comando | Parâmetros | Bytes |
|---:|---|---|---:|
| 0x01 | START | — | 1 |
| 0x02 | STOP | — | 1 |
| 0x03 | TARE | — | 1 |
| 0x04 | MODO_BRUTO | uint8: 1 liga, 0 desliga | 2 |
| 0x05 | SET_CALIBRACAO | fator float32, deslocamento int32 | 9 |

START inicia a aquisição e zera a sequência e o timestamp: a primeira amostra enviada depois dele tem sequência 0 e timestamp 0. STOP interrompe a aquisição, mas a fila do firmware ainda entrega os pacotes pendentes, o que pode levar dezenas de segundos num rádio lento; o bit 5 só desliga depois do último pacote, e é por ele, não por um intervalo sem pacotes, que o aplicativo sabe que a coleta terminou. Um STOP repetido durante o esvaziamento não tem efeito. A desconexão descarta a fila. TARE inicia a tara no firmware, sinalizada pelo bit 1 de status enquanto estiver em andamento, e ao terminar grava as contagens atuais como deslocamento. MODO_BRUTO liga ou desliga o envio de contagens do ADC, sinalizado pelo bit 4. SET_CALIBRACAO grava o fator e o deslocamento de calibração.

Os comandos não têm resposta direta. O efeito aparece na característica Estado, que notifica o aplicativo quando o status ou a calibração mudam; no caso de START e STOP, pelo bit 5.

## Estado

A característica Estado tem 13 bytes em little-endian:

| Offset | Bytes | Campo no formato | Tipo |
|---:|---:|---|---|
| 0 | 1 | version | uint8 |
| 1 | 2 | status | uint16 |
| 3 | 2 | rate_hz | uint16 |
| 5 | 4 | calibration_factor | float32 |
| 9 | 4 | calibration_offset | int32 |

`version` é a versão do protocolo, 2. `status` usa os mesmos bits do pacote de medição. `rate_hz` é a taxa nominal de amostragem em hertz, 1200; o tempo das amostras vem sempre dos timestamps. `calibration_factor` é o fator em mN por contagem e `calibration_offset` é o deslocamento em contagens, gravados por SET_CALIBRACAO; o deslocamento também é gravado por TARE.

A característica notifica o aplicativo quando `status`, `calibration_factor` ou `calibration_offset` mudam, e pode ser lida a qualquer momento.

## Bateria

A característica Bateria tem 13 bytes em little-endian e é atualizada a cada segundo pelo INA226, que mede a tensão do pack e a corrente de todo o equipamento. A notificação tem a menor prioridade: só sai com buffers livres no rádio e nunca atrasa a Medição. A leitura devolve sempre o último valor.

| Offset | Bytes | Campo | Tipo |
|---:|---:|---|---|
| 0 | 1 | version | uint8 |
| 1 | 1 | flags | uint8 |
| 2 | 2 | voltage_mV | uint16 |
| 4 | 2 | current_0_1mA | int16 |
| 6 | 2 | power_mW | uint16 |
| 8 | 1 | charge_pct | uint8 |
| 9 | 2 | runtime_min | uint16 |
| 11 | 2 | consumed_mAh | uint16 |

`version` é 1. `current_0_1mA` está em décimos de mA. `charge_pct` vale 255 quando a carga é desconhecida, e `runtime_min` vale 65535 quando a autonomia é desconhecida.

| Bit de flags | Significado |
|---:|---|
| 0 | INA226 respondendo; desligado, os demais campos devem ser ignorados |
| 1 | Carga estimada pela tensão, sem o contador de mAh desde uma carga completa |
| 2 | Bateria fraca: abaixo de 10,2 V, desliga acima de 10,4 V |
| 3 | Bateria crítica: abaixo de 9,6 V por 10 s; o firmware para a aquisição sozinho |
| 4 | Sem bateria: abaixo de 6 V, equipamento só no USB |
| 5 | Estouro no cálculo de corrente ou potência do INA226 |
| 6 | Carregando: tensão subindo com o carregador conectado; carga e autonomia desconhecidas |
| 7 | Reservado |

Com a bateria crítica, o bit 5 do Estado desliga sem STOP do aplicativo.

## Implementação no aplicativo

`PacoteMedicao.decodificar` converte um pacote de medição numa lista não modificável de `AmostraForca`. A sequência de cada amostra é a da primeira mais o índice, o timestamp é o da anterior mais `delta_us`, a força em mN é dividida por 1000 e o status do cabeçalho é repetido em todas as amostras, sem interpretação dos bits. No modo bruto, portanto, `forcaN` contém as contagens do ADC divididas por 1000; cabe a quem consome as amostras verificar o bit 4.

O decodificador lança `FormatException` para versão diferente de 2, `count` igual a zero, tamanho diferente de `16 + 6 × count`, `delta_us` diferente de zero na primeira amostra ou igual a zero nas seguintes.

`EstadoEquipamento.decodificar` lê os 13 bytes da característica Estado e expõe cada bit de status; lança `FormatException` para tamanho diferente de 13 ou versão diferente de 2.

`FonteForcaBle` implementa a fonte de força sobre uma `ConexaoEquipamento`. Ela decodifica cada pacote de medição, conta e ignora os inválidos, e transforma erro ou fim da conexão em erro no fluxo de amostras. Para parar, assina os Estados, envia STOP e espera o bit 5 desligar; a espera só falha se passarem 5 s sem pacote nem Estado, sem limite total. Depois do bit desligado, a fonte ainda aceita pacotes por 200 ms, caso as notificações de Medição e Estado cheguem fora de ordem. Para iniciar, se o Estado já mostrar o bit 5 ligado, faz a mesma parada; depois desliga o modo bruto se ele estiver ligado, envia START e espera o bit 5, por até 2 s; sem confirmação, envia STOP e falha. Se, durante a aquisição, o bit 5 desligar sem STOP do aplicativo, a fila já foi entregue: depois dos mesmos 200 ms, a fonte encerra o fluxo de amostras com o erro "O equipamento parou a medição sozinho.", e um pedido de parada nesse meio-tempo espera esse encerramento sem enviar STOP. Para tarar, envia TARE e espera o bit 1 ligar e desligar, por até 3 s. Os tempos são configuráveis no construtor.

`ConexaoEquipamentoBluetooth`, sobre o `flutter_blue_plus`, busca pelo UUID do serviço com tempo limite e para a busca antes de conectar. Ao conectar, descobre os serviços, pede MTU 247 e prioridade alta e ativa as notificações de Medição e Estado antes de qualquer escrita em Controle, que é feita com resposta. Uma desconexão pelo equipamento vira erro e fim do fluxo de medições.
