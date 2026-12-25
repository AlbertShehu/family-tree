const linkTypes = ['signup', 'recovery'] as const;

export interface EmailLink {
  tokenHash: string;
  type: (typeof linkTypes)[number];
}

/**
 * Lexon "#token_hash=…&type=…" nga adresa. Pranohen vetëm dy llojet që dërgojmë ne:
 * "email" p.sh. do të pranonte edhe një link rivendosjeje si konfirmim.
 */
export function readEmailLink(hash: string): EmailLink | null {
  const params = new URLSearchParams(hash.replace(/^#/, ''));
  const tokenHash = params.get('token_hash');
  const type = linkTypes.find((known) => known === params.get('type'));

  return tokenHash && type ? { tokenHash, type } : null;
}
