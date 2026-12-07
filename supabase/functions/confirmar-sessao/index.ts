import { lerLimitado, limiteGzip, verificar } from "./integridade.ts";

const uuid = /^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/;
const responder = (status: number, corpo: object) => Response.json(corpo, { status });

Deno.serve(async (pedido) => {
  if (pedido.method !== "POST") return responder(405, { erro: "metodo_invalido" });
  const token = pedido.headers.get("Authorization");
  if (!token?.startsWith("Bearer ")) return responder(401, { erro: "autenticacao_obrigatoria" });
  const url = Deno.env.get("SUPABASE_URL");
  const publica = Deno.env.get("SUPABASE_ANON_KEY");
  const interna = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!url || !publica || !interna) return responder(503, { erro: "configuracao_ausente" });

  try {
    const auth = await fetch(`${url}/auth/v1/user`, {
      headers: { apikey: publica, Authorization: token },
      signal: AbortSignal.timeout(10000),
    });
    if (!auth.ok) return responder(auth.status >= 500 ? 503 : 401, { erro: "autenticacao_falhou" });
    const usuario = await auth.json();
    if (typeof usuario.id !== "string" || !uuid.test(usuario.id) || usuario.is_anonymous) {
      return responder(403, { erro: "conta_invalida" });
    }

    let id: unknown;
    try {
      if (!pedido.body) throw new Error();
      const dados = await lerLimitado(pedido.body, 1024);
      id = JSON.parse(new TextDecoder().decode(dados)).id;
    } catch {
      return responder(400, { erro: "pedido_invalido" });
    }
    if (typeof id !== "string" || !uuid.test(id)) return responder(400, { erro: "id_invalido" });

    const rota = new URL(`${url}/rest/v1/sessoes_sincronizadas`);
    rota.searchParams.set("id", `eq.${id}`);
    rota.searchParams.set("usuario_id", `eq.${usuario.id}`);
    const acessoInterno = { apikey: interna, Authorization: `Bearer ${interna}` };
    const consulta = await fetch(rota, {
      headers: acessoInterno,
      signal: AbortSignal.timeout(10000),
    });
    if (!consulta.ok) return responder(503, { erro: "consulta_indisponivel" });
    const [manifesto] = await consulta.json();
    if (!manifesto) return responder(404, { erro: "sessao_indisponivel" });
    if (manifesto.estado === "completa") return responder(200, { id, estado: "completa" });

    const caminho = `${usuario.id}/${id}/amostras-v1.csv.gz`;
    const arquivo = await fetch(`${url}/storage/v1/object/authenticated/samba-amostras/${caminho}`, {
      headers: acessoInterno,
      signal: AbortSignal.timeout(20000),
    });
    if (!arquivo.ok || !arquivo.body) {
      return responder(arquivo.status >= 500 ? 503 : 409, { erro: "objeto_indisponivel" });
    }
    try {
      await verificar(await lerLimitado(arquivo.body, limiteGzip), manifesto);
    } catch {
      return responder(422, { erro: "integridade_divergente" });
    }

    // O objeto e o manifesto são imutáveis para o usuário. A atualização
    // condicional tolera duas confirmações concorrentes do mesmo conteúdo.
    rota.searchParams.set("estado", "eq.pendente");
    rota.searchParams.set("sha256", `eq.${manifesto.sha256}`);
    const confirmacao = await fetch(rota, {
      method: "PATCH",
      headers: { ...acessoInterno, "Content-Type": "application/json", Prefer: "return=representation" },
      body: JSON.stringify({ estado: "completa", confirmada_em: new Date().toISOString() }),
      signal: AbortSignal.timeout(10000),
    });
    if (!confirmacao.ok) return responder(503, { erro: "confirmacao_indisponivel" });
    if ((await confirmacao.json()).length === 0) {
      rota.searchParams.set("estado", "eq.completa");
      const repeticao = await fetch(rota, {
        headers: acessoInterno,
        signal: AbortSignal.timeout(10000),
      });
      if (!repeticao.ok || (await repeticao.json()).length === 0) {
        return responder(409, { erro: "manifesto_alterado" });
      }
    }
    return responder(200, { id, estado: "completa" });
  } catch {
    return responder(503, { erro: "servico_indisponivel" });
  }
});
