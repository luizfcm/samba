export const limiteGzip = 6 * 1024 * 1024;
const limiteCsv = 32 * 1024 * 1024;
const cabecalho = "sequencia,timestamp_us,forca_n,status";

export async function lerLimitado(
  stream: ReadableStream<Uint8Array>,
  limite: number,
): Promise<Uint8Array<ArrayBuffer>> {
  const reader = stream.getReader();
  const partes: Uint8Array[] = [];
  let tamanho = 0;
  try {
    while (true) {
      const { done, value } = await reader.read();
      if (done) break;
      tamanho += value.byteLength;
      if (tamanho > limite) throw new Error("limite_excedido");
      partes.push(value);
    }
  } catch (erro) {
    await reader.cancel().catch(() => {});
    throw erro;
  } finally {
    reader.releaseLock();
  }
  const bytes = new Uint8Array(tamanho);
  let posicao = 0;
  for (const parte of partes) {
    bytes.set(parte, posicao);
    posicao += parte.byteLength;
  }
  return bytes;
}

export async function verificar(
  bytes: Uint8Array<ArrayBuffer>,
  manifesto: { tamanho_bytes: number; sha256: string; total_amostras: number },
): Promise<void> {
  if (bytes.byteLength !== manifesto.tamanho_bytes || bytes.byteLength > limiteGzip) {
    throw new Error("tamanho_divergente");
  }
  const digest = new Uint8Array(await crypto.subtle.digest("SHA-256", bytes));
  const sha = Array.from(digest, (byte) => byte.toString(16).padStart(2, "0")).join("");
  if (sha !== manifesto.sha256) throw new Error("hash_divergente");

  const csv = await lerLimitado(
    new Blob([bytes]).stream().pipeThrough(new DecompressionStream("gzip")),
    limiteCsv,
  );
  const texto = new TextDecoder("utf-8", { fatal: true }).decode(csv);
  const fimCabecalho = texto.indexOf("\n");
  if (texto.slice(0, fimCabecalho) !== cabecalho || !texto.endsWith("\n")) {
    throw new Error("csv_invalido");
  }
  let total = 0;
  let sequencia = -1;
  let timestamp = -1;
  const inteiro = /^[0-9]+$/;
  const decimal = /^-?(?:[0-9]+(?:\.[0-9]+)?)(?:[eE][+-]?[0-9]+)?$/;
  for (let inicio = fimCabecalho + 1; inicio < texto.length;) {
    const fim = texto.indexOf("\n", inicio);
    const campos = texto.slice(inicio, fim).split(",");
    const [s, t, f, status] = campos;
    const proxima = Number(s);
    const tempo = Number(t);
    if (campos.length !== 4 || !inteiro.test(s) || !inteiro.test(t) ||
        !inteiro.test(status) || !decimal.test(f) || !Number.isFinite(Number(f)) ||
        ![proxima, tempo, Number(status)].every(Number.isSafeInteger) ||
        proxima <= sequencia || tempo <= timestamp || ++total > manifesto.total_amostras) {
      throw new Error("amostra_invalida");
    }
    sequencia = proxima;
    timestamp = tempo;
    inicio = fim + 1;
  }
  if (total === 0 || total !== manifesto.total_amostras) {
    throw new Error("contagem_divergente");
  }
}
