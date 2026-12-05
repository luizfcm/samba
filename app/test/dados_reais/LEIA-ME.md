# Coletas reais de salto

Duas coletas de salto vertical gravadas com a plataforma do projeto, usadas como referência nos testes do `ProcessadorSalto`:

- `samba_salto_2026-11-30_11-08-38.csv`: 30/11/2026, 1 salto. A gravação termina alguns segundos antes do fim da fila da placa, mas o salto está completo.
- `samba_salto_2026-12-01_17-07-17.csv`: 01/12/2026, 3 saltos.

Formato da exportação do app: `sequencia,timestamp_us,forca_n,status`, cerca de 1164,5 amostras por segundo pelos timestamps. A força já vem com o sinal do exercício, positiva no salto.

Plataforma com célula de carga tipo S de 2 t e ADS1220 com ganho 128, firmware 2.1.0, tara com a plataforma vazia no início de cada coleta. Os arquivos não identificam a pessoa.

A força absoluta não vale: a plataforma ainda tem variação mecânica, e o peso da pessoa parada oscila de 3% a 10%. Por isso só os tempos de voo servem de referência; as métricas que vêm da força servem para conferir que o processador as marca como inconsistentes.
