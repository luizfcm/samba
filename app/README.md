# Aplicativo SAMBA

Aplicativo Flutter do SAMBA para Android, identificado pelo pacote Dart `samba_app`. Mede força com a plataforma do projeto pelo Bluetooth.

## O que o app faz

- **Conta:** o uso exige login. O cadastro pede nome, e-mail, senha, peso e altura, que ficam na conta do Supabase e aparecem no perfil. Nome, peso e altura podem ser editados no perfil, e a alteração é salva na conta. Em "Esqueci a senha", o app envia um link de recuperação por e-mail.
- **Conexão com a plataforma:** busca o equipamento pelo Bluetooth, conecta, tara e mostra o estado e a carga da bateria.
- **Exercícios:** remada e extensora são processadas como isometria (pico, média dos picos, RFD, força sustentada e variabilidade); o salto vertical, pelo tempo de voo.
- **Medição:** curva de força ao vivo, com força-alvo opcional.
- **Resultado:** gráfico da sessão, cartões de métricas e avisos de saturação, erro no conversor, calibração e medição interrompida.
- **Histórico:** as sessões salvas ficam no aparelho, em SQLite, separadas por conta, e voltam a abrir na tela de resultado.
- **Sincronização:** em Histórico, o botão "Sincronizar agora" envia ao Supabase as sessões ainda não enviadas e recupera as da mesma conta que faltam no aparelho. Salvar não depende da rede.
- **Exportação:** o CSV da sessão sai pela janela de compartilhamento do Android.

## Organização

- `lib/nucleo/`: aquisição (fonte do equipamento e fonte simulada), protocolo BLE v2, conexão Bluetooth, modelos, banco local, autenticação e sincronização com o Supabase.
- `lib/funcionalidades/`: domínio (métricas, processadores da isometria e do salto, sessão) e aplicação (controlador da medição, gerenciador do equipamento, resumo, CSV e histórico).
- `lib/interface/`: telas e componentes visuais.
- `test/`: acompanha a organização de `lib/`; `test/dados_reais/` guarda coletas reais de salto.

Os diretórios de Android, iOS, Linux, macOS, Web e Windows contêm a estrutura de plataforma gerada pelo Flutter; só o Android é usado no projeto.

## Dados simulados

O modo de dados simulados, para demonstrar o app sem o equipamento, só existe na versão de depuração (`kDebugMode`). No APK de release, o interruptor não aparece e o gerenciador do equipamento recusa esse modo: as medições usam só a plataforma.

## Salto

No salto, o app mostra só as métricas do tempo de voo: altura do melhor salto, altura média, velocidade de decolagem, potência estimada (equação de Sayers, com o peso da conta), índice de fadiga e tempo de voo. A força absoluta medida pela plataforma ainda não é confiável: o processador continua calculando as métricas de força e marca os saltos em que ela não confere com o voo, mas elas não são exibidas. As coletas reais de referência estão em `test/dados_reais/`, e as fórmulas, em [Métricas de força](../docs/metrics.md).

## Conta e Supabase

O app exige login. Sem as chaves do Supabase, ele abre só uma tela pedindo a configuração.

Copie `supabase.exemplo.json` para `supabase.json`, nesta pasta, e preencha com a URL e a chave publicável do projeto. O `supabase.json` fica fora do controle de versão.

```sh
cd app
flutter run --dart-define-from-file=supabase.json
```

O que precisa estar publicado no Supabase (tabela, bucket e função) está em [Sincronização com o Supabase](../docs/sincronizacao_supabase.md).

### Links do e-mail

Os e-mails de confirmação de cadastro e de recuperação de senha trazem links que abrem o app: `samba-auth://confirmacao` e `samba-auth://recuperacao`. As duas URLs precisam estar nas **Redirect URLs** do Supabase (Auth → URL Configuration). O link de recuperação entra na conta e abre a tela de nova senha antes da Home; ele precisa ser aberto no mesmo aparelho em que a recuperação foi pedida, porque o código de verificação fica guardado nele.

Sem um SMTP próprio configurado no Supabase, o serviço de e-mail padrão só entrega para os e-mails da equipe do projeto (os membros da organização no Supabase) e tem limite de poucos e-mails por hora. Para outros endereços, o app mostra "Não foi possível enviar o e-mail para este endereço."; ao passar do limite, "Muitos pedidos. Tente de novo mais tarde.".

## Build de release

```sh
cd app
flutter build apk --release --dart-define-from-file=supabase.json
```

O APK fica em `app/build/app/outputs/flutter-apk/app-release.apk`.

As instruções de execução e validação estão no [README do projeto](../README.md).
