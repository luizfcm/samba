# Aplicativo SAMBA

Aplicativo Flutter do SAMBA para Android, identificado pelo pacote Dart `samba_app`. Mede força com a plataforma do projeto pelo Bluetooth.

## O que o app faz

- **Conexão com a plataforma:** busca o equipamento pelo Bluetooth, conecta, tara e mostra o estado e a carga da bateria.
- **Exercícios:** remada e extensora são processadas como isometria (pico, média dos picos, RFD, força sustentada e variabilidade); o salto vertical, pelo tempo de voo.
- **Medição:** curva de força ao vivo, com força-alvo opcional.
- **Resultado:** gráfico da sessão, cartões de métricas e avisos de saturação, erro no conversor, calibração e medição interrompida.
- **Histórico:** as sessões salvas ficam no aparelho, em SQLite, e voltam a abrir na tela de resultado.
- **Exportação:** o CSV da sessão sai pela janela de compartilhamento do Android.

## Organização

- `lib/nucleo/`: aquisição (fonte do equipamento e fonte simulada), protocolo BLE v2, conexão Bluetooth, modelos e banco local.
- `lib/funcionalidades/`: domínio (métricas, processadores da isometria e do salto, sessão) e aplicação (controlador da medição, gerenciador do equipamento, resumo, CSV e histórico).
- `lib/interface/`: telas e componentes visuais.
- `test/`: acompanha a organização de `lib/`; `test/dados_reais/` guarda coletas reais de salto.

Os diretórios de Android, iOS, Linux, macOS, Web e Windows contêm a estrutura de plataforma gerada pelo Flutter; só o Android é usado no projeto.

## Dados simulados

O modo de dados simulados, para demonstrar o app sem o equipamento, só existe na versão de depuração (`kDebugMode`). No APK de release, o interruptor não aparece e o gerenciador do equipamento recusa esse modo: as medições usam só a plataforma.

## Salto

A altura do salto, a altura média e o índice de fadiga vêm só do tempo de voo, porque a força absoluta medida pela plataforma ainda não é confiável. As métricas que dependem da força (massa, potência, impulso e frenagem) só aparecem quando a altura calculada pela força confere com a do voo; caso contrário, a tela de resultado mostra um aviso e as oculta. As coletas reais usadas como referência estão em `test/dados_reais/`, e as fórmulas, em [Métricas de força](../docs/metrics.md).

## Build de release

```sh
cd app
flutter build apk --release
```

O APK fica em `app/build/app/outputs/flutter-apk/app-release.apk`.

Configuração da conta: a completar.

As instruções de execução e validação estão no [README do projeto](../README.md).
