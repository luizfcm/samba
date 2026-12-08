# Coletas reais

## Salto

Coletas de salto vertical gravadas com a plataforma do projeto, usadas como referência nos testes do `ProcessadorSalto`:

- `samba_salto_2026-11-30_11-08-38.csv`: 30/11/2026, 1 salto. A gravação termina alguns segundos antes do fim da fila da placa, mas o salto está completo.
- `samba_salto_2026-12-01_17-07-17.csv`: 01/12/2026, 3 saltos.
- `samba_salto_2026-12-07_12-38-35.csv`: 07/12/2026, 5 saltos; só o 1º e o 3º têm 1 s parado antes.
- `samba_salto_2026-12-07_12-40-33.csv`: 07/12/2026, 8 saltos contínuos; só o 1º tem 1 s parado antes.
- `samba_salto_2026-12-07_12-41-30.csv`: 07/12/2026, 8 saltos contínuos; só o 1º tem 1 s parado antes.

Formato da exportação do app: `sequencia,timestamp_us,forca_n,status`, cerca de 1164,5 amostras por segundo pelos timestamps. A força já vem com o sinal do exercício, positiva no salto.

Plataforma com célula de carga tipo S de 2 t e ADS1220 com ganho 128, com tara feita com a plataforma vazia antes de cada coleta. As coletas de 30/11 e 01/12 usam o firmware 2.1.0; as de 07/12, o firmware da `main` de 07/12, que encerra a coleta pelo bit 5. Nas de 07/12, a gravação começa com a pessoa já parada em cima da plataforma, e a massa real é de cerca de 76 kg. Os arquivos não identificam a pessoa.

A força absoluta não vale: a plataforma ainda tem variação mecânica, e o peso da pessoa parada oscila de 3% a 10%. Por isso só os tempos de voo servem de referência; as métricas que vêm da força servem para conferir que o processador as marca como inconsistentes.

## Isometria

Coletas feitas na academia em 07/12/2026, com a célula presa a aparelhos de musculação, usadas como referência no resumo da isometria:

- `samba_extensora_2026-12-07_21-25-34.csv`: extensora, 10 repetições. Perto de 1,1 s, antes da primeira repetição, há um ajuste de cerca de 0,1 s com força negativa.
- `samba_remada_2026-12-07_21-32-25.csv`: remada, 10 repetições.
- `samba_remada_2026-12-07_21-33-47.csv`: remada, 7 repetições.

Mesmo formato das coletas de salto; aqui a força é a tração, positiva. A calibração foi feita em compressão: a tração ainda não foi validada com massa conhecida, então os valores em N servem para conferir o processamento, não como medida de referência.
