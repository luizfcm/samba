import { verificar } from "./integridade.ts";

const cabecalho = "sequencia,timestamp_us,forca_n,status\n";

async function preparar(csv: string, total_amostras: number) {
  const gzip = new Blob([csv]).stream().pipeThrough(new CompressionStream("gzip"));
  const bytes = new Uint8Array(await new Response(gzip).arrayBuffer());
  const digest = new Uint8Array(await crypto.subtle.digest("SHA-256", bytes));
  const sha256 = Array.from(digest, (b) => b.toString(16).padStart(2, "0")).join("");
  return { bytes, manifesto: { total_amostras, tamanho_bytes: bytes.length, sha256 } };
}

Deno.test("aceita CSV válido com lacuna, força negativa e precisão decimal", async () => {
  const { bytes, manifesto } = await preparar(cabecalho + "1,0,-1.23456789,0\n4,5000,1.2e-7,3\n", 2);
  await verificar(bytes, manifesto);
});

async function deveRejeitar(operacao: Promise<void>, esperado: string) {
  try {
    await operacao;
  } catch (erro) {
    if (erro instanceof Error && erro.message === esperado) return;
    throw erro;
  }
  throw new Error("Arquivo inválido foi aceito");
}

Deno.test("rejeita hash incorreto e contagem declarada incorreta", async () => {
  const { bytes, manifesto } = await preparar(cabecalho + "1,0,2.5,0\n", 2);
  await deveRejeitar(verificar(bytes, manifesto), "contagem_divergente");
  await deveRejeitar(verificar(bytes, { ...manifesto, sha256: "0".repeat(64) }), "hash_divergente");
});

Deno.test("rejeita sequência repetida mesmo quando o hash confere", async () => {
  const { bytes, manifesto } = await preparar(cabecalho + "1,0,4.0,0\n1,1000,5.0,1\n", 2);
  await deveRejeitar(verificar(bytes, manifesto), "amostra_invalida");
});
