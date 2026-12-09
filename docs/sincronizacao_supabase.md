# Sincronização manual do SAMBA

O SQLite v3 continua sendo a fonte de dados usada pelo Histórico. Salvar um treino requer a conta local ativa e grava tudo no SQLite, sem consultar a rede. Em **Histórico → Sincronizar agora**, o serviço envia as sessões pendentes da conta e recupera sessões completas que ainda não existem no dispositivo. Uma sessão local existente continua intacta.

## Protocolo

1. O cliente registra um manifesto PostgreSQL pendente, identificado por `(usuario_id, id)`. O UUID vem do SQLite. O manifesto inclui exercício, início UTC, frequência, métricas e suas versões, contagem, tamanho e SHA-256 dos bytes gzip. O registro e o objeto ficam imutáveis para o usuário após a criação.
2. O cliente envia o CSV gzip ao bucket privado `samba-amostras`, no caminho `<usuario_id>/<sessao_id>/amostras-v1.csv.gz`, com `upsert: false`. O CSV usa UTF-8, cabeçalho `sequencia,timestamp_us,forca_n,status`, ponto decimal e termina cada linha com LF.
3. A Edge Function valida o token junto ao Auth, rejeita contas anônimas, localiza o manifesto pelo ID e pelo proprietário autenticado, baixa o objeto efetivamente armazenado e confere tamanho, SHA-256, formato, ordem e contagem. Só então muda a linha para `completa`. Um objeto ainda pendente fica indisponível para download no cliente.
4. O cliente só confirma no SQLite após receber confirmação da função ou encontrar um manifesto completo compatível na tentativa seguinte. Após uma falha, o próximo toque reaproveita o mesmo UUID e caminho. O backend valida um objeto já presente antes de concluir. Um manifesto divergente é rejeitado.
5. A recuperação consulta apenas manifestos completos da conta, baixa o objeto privado, revalida tamanho, hash, contagem e conteúdo e insere o treino em uma transação SQLite. São preservados o UUID, a data de início, a frequência, os destaques versionados e as amostras, inclusive lacunas de sequência. A versão v3 não grava um horário de término separado.

O mesmo `ServicoSincronizacao.sincronizar()` pode ser chamado futuramente após salvar, na inicialização autenticada e ao voltar a conectividade, com `recuperar: false` quando a intenção for somente enviar. Atualmente só o botão o chama. Os pedidos têm prazo e a execução é serializada no dispositivo. Uma troca de conta impede novas etapas, mas não recolhe um pedido já enviado.

## Implantação no Supabase, somente após autorização

1. No painel do projeto de teste, localize **Project Settings → API Keys** e guarde a URL raiz e a chave publicável para a execução do Flutter. Confirme que o provedor Email continua habilitado. Mantenha `samba-auth://confirmacao` (confirmação de cadastro) e `samba-auth://recuperacao` (recuperação de senha) nas **Redirect URLs** de Auth.
2. Instale a [Supabase CLI](https://supabase.com/docs/guides/local-development/cli/getting-started). Na raiz do repositório, inicialize a configuração local se `supabase/config.toml` ainda não existir. Autentique e vincule o projeto de teste pelo seu **Project Ref**.

   ```powershell
   supabase init
   supabase login
   supabase link --project-ref SEU_PROJECT_REF
   supabase migration list
   supabase db push --dry-run
   ```

3. Confira no dry-run que a migração pendente esperada é `20261206000100_sessoes_sincronizadas.sql`. Se o histórico remoto divergir, pare e revise a implantação com a equipe. Com o dry-run correto, aplique e publique:

   ```powershell
   supabase db push
   supabase functions deploy confirmar-sessao --project-ref SEU_PROJECT_REF --no-verify-jwt
   ```

   O deploy desativa a verificação do gateway da função, pois o próprio handler faz a validação obrigatória do token com o Auth antes de acessar dados. No painel da função, confirme a disponibilidade dos segredos de runtime `SUPABASE_URL`, `SUPABASE_ANON_KEY` e `SUPABASE_SERVICE_ROLE_KEY`. A chave administrativa é usada exclusivamente pelo servidor. O Flutter recebe apenas a chave publicável e o token da própria sessão em tempo de execução.
4. No painel, confira a tabela `public.sessoes_sincronizadas` com RLS habilitada e o bucket `samba-amostras` **privado**. A migração cria o bucket e as políticas. As contas podem inserir o próprio manifesto pendente, consultar apenas os próprios manifestos, criar o objeto canônico e baixar os próprios objetos completos. Atualização e exclusão de objetos pelo cliente são bloqueadas.
5. Na máquina de desenvolvimento, o verificador de conteúdo pode ser executado sem credenciais com `deno test supabase/functions/confirmar-sessao/integridade_test.ts`. Para validar RLS e a função de ponta a ponta, use o Supabase local ou o projeto de teste autorizado. Os testes Flutter com transporte simulado não validam as políticas instaladas nem o gateway real.

Referências: [Autenticação de Edge Functions](https://supabase.com/docs/guides/functions/auth), [RLS](https://supabase.com/docs/guides/database/postgres/row-level-security) e [controle de acesso do Storage](https://supabase.com/docs/guides/storage/security/access-control).

## Teste integrado no SAMBA_Frontend, após autorização

Na primeira operação que abrir um banco v1, a migração existente descarta apenas seus treinos e amostras de teste. Os bancos v2 preservam todas as sessões e amostras ao migrar. Use duas contas de teste já confirmadas e instâncias com SQLite separado para testar a restauração. Por exemplo, use outro AVD de teste ou outro dispositivo, mantendo os dados do `SAMBA_Frontend`.

1. Abra o AVD `SAMBA_Frontend`, veja o identificador em `flutter devices` e execute na pasta `app`:

   ```powershell
   flutter run -d ID_DO_DISPOSITIVO `
     --dart-define=SUPABASE_URL=https://SEU_PROJECT_REF.supabase.co `
     --dart-define=SUPABASE_PUBLISHABLE_KEY=SUA_CHAVE_PUBLICAVEL
   ```

2. Entre com A, desligue a rede, faça uma medição simulada e salve. Confira Histórico, detalhe e gráfico. Toque **Sincronizar agora** e confira que o erro mantém o treino local. Religue a rede e confirme que o estado permanece pendente até tocar novamente.
3. Toque **Sincronizar agora**. Verifique o estado **Sincronizado**, a linha completa e o único objeto no caminho canônico. Repita e confira que não surge outro objeto ou linha. Para interromper um envio, corte a rede durante a operação e depois reexecute com a mesma conta.
4. Saia e entre com B. Confirme que o Histórico local não mostra A e que a sincronização não recupera os treinos de A. Salve e sincronize um treino de B para confirmar o caminho inverso. Com o token de B, verifique no ambiente de teste que a API não retorna o manifesto de A e que o download e a confirmação diretos do UUID de A falham. Repita sem token.
5. Na segunda instância, entre com A e toque **Sincronizar agora**. Confira UUID, data, frequência, métricas, gráfico e CSV comparados à origem. Repita e confira que nenhuma sessão local foi duplicada ou substituída.

## Limites desta versão

- Arquivo gzip de até **6 MiB** e CSV descompactado de até **32 MiB**. A sessão acima do limite permanece pendente no SQLite. Uma falha de rede repete o upload completo quando necessário. TUS, divisão do arquivo e limpeza automática de objetos pendentes estão fora desta versão.
- O armazenamento e o PostgreSQL não compartilham uma transação. Um manifesto pendente ou seu objeto pode permanecer no servidor até uma nova tentativa. Um objeto divergente exige investigação administrativa no ambiente apropriado, sem sobrescrita automática.
- A função verifica os dados brutos armazenados e os metadados de integridade. Os destaques são calculados pelo app e preservados, sem recálculo pelo servidor. Destaques de um manifesto já registrado ficam como no primeiro envio, inclusive quando estavam pendentes na v3.
- O formato, as políticas e os caminhos são independentes do sincronizador experimental anterior. O botão experimental continua com o comportamento existente.
