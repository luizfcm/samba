# Métricas de força

As forças estão em newtons e os timestamps em microssegundos.

## Métricas gerais

`calcularMetricasForca` recebe uma lista de `AmostraForca` e retorna `MetricasForca`:

| Campo | Métrica | Unidade | Cálculo |
|---|---|---|---|
| `forcaMaximaN` | Força máxima | N | Maior valor da lista, sem valor absoluto |
| `forcaMediaN` | Força média | N | Média aritmética das amostras, sem ponderação pelo tempo |
| `duracaoS` | Duração | s | Diferença entre o último e o primeiro timestamp, dividida por 10⁶ |
| `impulsoNs` | Impulso | N·s | Integração trapezoidal da força com os intervalos medidos |

A contribuição de cada par de amostras consecutivas ao impulso é:

```text
Δt = (timestampUs[i] − timestampUs[i−1]) / 10⁶
impulso = (forcaN[i−1] + forcaN[i]) × Δt / 2
```

Forças e impulsos negativos são preservados.

## Isometria

`ProcessadorIsometria`, usado em remada e extensora, retorna `ResultadoIsometria`:

| Campo | Métrica | Unidade | Cálculo |
|---|---|---|---|
| `metricas` | Métricas de força | — | `calcularMetricasForca` sobre a série; o pico é `metricas.forcaMaximaN` |
| `instantePicoS` | Instante do pico | s | Primeira amostra com força igual ao pico |
| `repeticoes` | Repetições | — | Lista não modificável de `ResultadoRepeticao`, em ordem |
| `mediaPicosN` | Média dos picos | N | Média de `picoN` das repetições; nula sem repetições |

Cada repetição vem de `detectarRepeticoes` com os valores padrão, e suas métricas, de `calcularMetricasForca` sobre o trecho:

| Campo | Métrica | Unidade | Cálculo |
|---|---|---|---|
| `inicioS` | Início | s | Primeira amostra do trecho |
| `duracaoS` | Duração | s | `duracaoS` do trecho |
| `picoN` | Pico | N | `forcaMaximaN` do trecho |
| `instantePicoS` | Instante do pico | s | Primeira amostra do trecho com força igual ao pico |
| `impulsoNs` | Impulso | N·s | `impulsoNs` do trecho |

Todos os instantes são relativos à primeira amostra da série. Em empate no pico, vale o primeiro instante. O mapa de parâmetros não é usado.

### RFD e força sustentada

`ProcessadorIsometria({limiarInicioN = 10, janelasRfdUs = [50000, 100000, 200000], janelaRfdMaximaUs = 20000, janelaForcaSustentadaUs = 1000000, calculoRfdMaxima = CalculoRfd(MetodoRfd.minimosQuadrados, mediaMovelUs: 10000)})` acrescenta a cada repetição, sempre pelos timestamps:

| Campo | Métrica | Unidade | Cálculo |
|---|---|---|---|
| `inicioContracaoS` | Início da contração | s | Última amostra antes do início detectado com força ≤ linha de base + `limiarInicioN`; a linha de base é a mediana da força desde o fim da repetição anterior (ou o início da série) até o início detectado |
| `rfdJanelas` | RFD média | N/s | `(F(início + janela) − F(início)) / janela` para cada janela de `janelasRfdUs`; nula se a repetição terminar antes do fim da janela |
| `rfdMaxima` | RFD máxima | N/s | Maior inclinação numa janela de `janelaRfdMaximaUs` que começa em `t`, para `t` de amostra em amostra do início da contração até o pico, com o cálculo de `calculoRfdMaxima` |
| `rfdPercentualPorS` | RFD relativa | %Fmáx/s | Cada RFD dividida por `picoN`, vezes 100 |
| `forcaSustentadaN` | Força sustentada | N | Maior média das amostras numa janela de `janelaForcaSustentadaUs` dentro da repetição |
| `desvioForcaSustentadaN` | Variabilidade | N | Desvio padrão das amostras dessa janela |
| `coeficienteVariacaoPercentual` | Coeficiente de variação | % | Desvio dessa janela dividido pela sua média, vezes 100 |

`F(t)` entre amostras é interpolada linearmente pelo tempo. `CalculoRfd(metodo, {mediaMovelUs = 0})` define a inclinação da RFD máxima: com `MetodoRfd.pontas`, `(F(t + janela) − F(t)) / janela`; com `MetodoRfd.minimosQuadrados`, a reta de mínimos quadrados das amostras com timestamp entre `t` e `t + janela`, ou as pontas se houver menos de duas. Com `mediaMovelUs` positiva, cada força é antes trocada pela média das amostras a até `mediaMovelUs / 2` dela no tempo. O padrão, mínimos quadrados depois de uma média de 10 ms, reduz o viés para cima que o ruído causa na maior inclinação; as RFDs de `janelasRfdUs` usam sempre as pontas, que são a definição da RFD média na janela. A força sustentada, o desvio e o coeficiente são nulos quando a repetição dura menos que a janela; a RFD máxima é nula quando a janela não cabe entre o início da contração e o pico.

## Detecção de repetições

`detectarRepeticoes(amostras, {fracaoInicio = 0.2, fracaoFim = 0.1, duracaoMinimaUs = 300000, percentilLinhaBase = 0.1})` devolve uma lista não modificável de `Repeticao`, com `indiceInicio` e `indiceFim` (exclusivo) na lista de amostras.

O pico é a maior força da série, e a linha de base é o percentil `percentilLinhaBase` (padrão 0,1) da força da série inteira, que representa o repouso mesmo com descansos curtos, enquanto ele ocupar mais que essa fração da série. Os limiares são `linha de base + fração × (pico − linha de base)`: uma repetição começa na primeira amostra com força maior ou igual ao limiar de `fracaoInicio` e termina na primeira amostra seguinte com força menor que o limiar de `fracaoFim`, que fica fora do trecho. Assim, uma pré-carga no repouso não faz as repetições se juntarem. Se a série acabar durante uma contração, a repetição vai até a última amostra. Como os limiares dependem do pico de toda a série, um pico isolado alto eleva os limiares das demais repetições.

São descartados os trechos com menos de duas amostras ou com duração menor que `duracaoMinimaUs`, medida do timestamp da primeira à última amostra do trecho. Lista vazia, pico menor ou igual a zero ou pico igual à linha de base devolve lista vazia.

## Salto

`ProcessadorSalto({duracaoJanelaPesoUs = 1000000, forcaMinimaRepousoN = 200, fracaoVoo = 0.1, duracaoMinimaVooUs = 100000, duracaoMaximaVooUs = 1000000, duracaoConfirmacaoAterrissagemUs = 20000, duracaoMinimaContatoUs = 100000, desviosInicioMovimento = 5, antecedenciaIntegracaoUs = 30000, diferencaMaximaAlturasPercentual = 15})` retorna `ResultadoSalto`, com g = 9,81 m/s². O mapa de parâmetros não é usado.

Uma janela estável tem `duracaoJanelaPesoUs`, média da força acima de `forcaMinimaRepousoN` e desvio padrão abaixo de 2% da média; o mínimo evita confundir a plataforma vazia com a pessoa parada. A primeira janela estável da série dá o peso usado só para achar os voos; sem ela, o resultado vem vazio. Um voo começa na primeira amostra com força menor que `fracaoVoo × peso`, a decolagem, e só termina quando a força fica maior ou igual a esse limite por pelo menos `duracaoConfirmacaoAterrissagemUs`; a aterrissagem é a primeira amostra desse trecho. Cruzamentos mais curtos, causados pela vibração da plataforma, fazem parte do voo. Uma vibração mais longa confirma uma aterrissagem falsa no meio do voo; por isso, um trecho de pelo menos `duracaoMinimaVooUs` que começa menos de `duracaoMinimaContatoUs` depois da aterrissagem anterior é unido ao voo anterior, da primeira decolagem à última aterrissagem, porque o apoio entre dois saltos dura bem mais. Trechos mais curtos depois do contato, como a queda da força logo após o impacto da aterrissagem, não são unidos. O voo precisa durar de `duracaoMinimaVooUs` a `duracaoMaximaVooUs`; trechos mais longos são a pessoa fora da plataforma e são ignorados. A força abaixo do limite antes da primeira amostra acima dele é a plataforma vazia no começo da série, não voo. Todo voo vira um salto, com as métricas do tempo de voo. As métricas da força só existem quando o salto tem o próprio peso, do repouso logo antes dele: a última janela estável procurada para trás a partir da decolagem, sem passar da aterrissagem do salto anterior ou do começo da série. Sem essa janela, como em saltos contínuos, o salto conta só pelo voo: `massaKg`, `inicioS` e as métricas da força são nulos, `pontos` fica vazio e `forcaConsistente` é falso. O início do movimento segue Owen et al. (2014): a primeira amostra, a partir do começo dessa janela, com `|F − peso| > desviosInicioMovimento × σ`, em que o peso e σ são a média e o desvio padrão da janela. Como a janela achada para trás pode terminar já no começo do movimento, o peso e σ são refeitos só com as amostras dela anteriores ao início do movimento, e o início é procurado de novo, até ele parar de mudar. O início do salto, onde começa a integração, é a primeira amostra a até `antecedenciaIntegracaoUs` antes do início do movimento, sem voltar para antes da aterrissagem do salto anterior.

A janela de 1 s segue a recomendação de pelo menos 1 s de repouso para pesar a pessoa. Nas coletas reais, janelas de 250 ms pegaram um trecho quase parado no meio do contramovimento, e janelas de 2 s não couberam entre dois saltos seguidos.

Do início até a última amostra antes da decolagem, cada `PontoSalto` traz:

```text
a = (F − m·g) / m
v[i] = v[i−1] + (a[i−1] + a[i]) × Δt / 2,  com v = 0 no início
P = F · v
```

| Campo | Métrica | Unidade | Cálculo |
|---|---|---|---|
| `massaKg` | Massa do salto | kg | Peso do repouso antes do salto dividido por g; é o `m` da integração |
| `inicioS`, `decolagemS`, `aterrissagemS` | Instantes | s | Relativos à primeira amostra da série |
| `tempoVooS` | Tempo de voo | s | Aterrissagem menos decolagem |
| `velocidadeDecolagemMs` | Velocidade de decolagem | m/s | Velocidade da última amostra antes do voo |
| `alturaVooM` | Altura pelo voo | m | `g × tempoVooS² / 8` |
| `alturaVelocidadeM` | Altura pela velocidade | m | `velocidadeDecolagemMs² / (2 × g)` |
| `velocidadeDecolagemVooMs` | Velocidade de decolagem pelo voo | m/s | `g × tempoVooS / 2`, sem depender da força |
| `potenciaMaximaW` | Potência máxima | W | Maior `P` do início à decolagem |
| `forcaMaximaN` | Força máxima | N | Maior força do início à decolagem |
| `forcaConsistente` | Força consistente | — | Força medida, velocidade de decolagem positiva e diferença absoluta entre `alturaVelocidadeM` e `alturaVooM` de até `diferencaMaximaAlturasPercentual` % de `alturaVooM` |

As duas alturas medem o mesmo salto por caminhos independentes: a do voo depende só dos instantes de decolagem e aterrissagem, e a da velocidade, da integração da força. Numa plataforma em boas condições elas diferem pouco, com a do voo um pouco maior porque a pessoa costuma aterrissar mais flexionada do que decola. Uma diferença acima do limite indica força mal medida, por calibração, deslocamento ou vibração da plataforma: as métricas que vêm da força (velocidades, potências, impulsos, RFD e fases) deixam de ser confiáveis, e as do tempo de voo (`alturaVooM`, `alturaMediaM`, `melhorSalto` e `indiceFadigaPercentual`) não são afetadas. O padrão de 15% fica acima da diferença esperada entre os dois métodos e só marca o salto quando a força está claramente errada.

As fases são separadas pela velocidade. A frenagem (excêntrica) vai do instante de velocidade mínima até a primeira amostra seguinte com `v ≥ 0`, o ponto mais baixo; a propulsão (concêntrica) vai do ponto mais baixo até a última amostra antes da decolagem. Sem velocidade negativa que volte a zero antes da decolagem, as métricas da frenagem são nulas e a propulsão começa no início do salto. Integrais pela regra do trapézio com os intervalos medidos:

| Campo | Métrica | Unidade | Cálculo |
|---|---|---|---|
| `velocidadeMinimaMs` | Velocidade mínima | m/s | Menor `v` do salto |
| `tempoFrenagemS` | Tempo de frenagem | s | Duração da frenagem |
| `impulsoExcentricoNs` | Impulso excêntrico | N·s | `∫ (F − m·g) dt` na frenagem |
| `rfdFrenagemNPorS` | RFD da frenagem | N/s | `(F no fim − F no início) / tempoFrenagemS` |
| `impulsoConcentricoNs` | Impulso concêntrico | N·s | `∫ (F − m·g) dt` na propulsão |
| `forcaMaximaConcentricaN` | Força máxima concêntrica | N | Maior força na propulsão |
| `potenciaMediaConcentricaW` | Potência média concêntrica | W | `∫ P dt` na propulsão dividida pela sua duração; nula se a propulsão tiver uma amostra só |

`ResultadoSalto` traz `massaKg`, a mediana das massas dos saltos com repouso antes ou, sem nenhum, a da primeira janela estável, a lista não modificável de saltos, `alturaMediaM` (média de `alturaVooM`) e `melhorSalto` (maior `alturaVooM`, o primeiro em empate), ambos sobre todos os saltos e nulos sem saltos. `indiceFadigaPercentual` é `100 × (1 − soma das alturas / (melhor altura × número de saltos))`, com as alturas pelo voo, e é nulo com menos de dois saltos.

O resumo do salto traz do melhor salto, só pelo tempo de voo, `tempoVooS`, `velocidadeDecolagemMs` (de `velocidadeDecolagemVooMs`) e `potenciaEstimadaW`, a potência de pico de Sayers et al. (1999): `60,7 × h + 45,3 × m − 2055`, com `h` a `alturaVooM` em cm e `m` a massa corporal informada na conta, passada a `resumirSessao` em `massaCorporalKg`. A massa medida pela plataforma não entra; sem massa informada, ou com massa zero ou negativa, a potência é nula.

## Validação

- `calcularMetricasForca` exige pelo menos duas amostras.
- `calcularMetricasForca`, `detectarRepeticoes` e `ProcessadorSalto` exigem timestamps estritamente crescentes.
- `detectarRepeticoes` exige frações em (0, 1], `fracaoFim` menor que `fracaoInicio` e `percentilLinhaBase` em [0, 1).
- `ProcessadorIsometria` exige `limiarInicioN` maior ou igual a zero e janelas positivas.
- Entradas inválidas produzem `ArgumentError`; `ProcessadorIsometria` repassa os erros de timestamps sem alteração.
- Dados insuficientes não são erro. Com menos de duas amostras, `ProcessadorIsometria` devolve `metricas` e `instantePicoS` nulos e nenhuma repetição. Sem uma janela de repouso que atenda às condições da massa, inclusive numa série mais curta que `duracaoJanelaPesoUs`, `ProcessadorSalto` devolve `massaKg` nula e nenhum salto. `resumirSessao` transforma esses casos em `ResumoNaoProcessado`, com o motivo para o usuário.
