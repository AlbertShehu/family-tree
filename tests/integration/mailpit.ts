import { local } from './helpers';

export interface Email {
  subject: string;
  html: string;
  /** Linku i parë i emailit, pra ai i butonit. */
  link: URL;
}

interface Search {
  messages: { ID: string }[];
}

interface Message {
  Subject: string;
  HTML: string;
}

async function get<T>(path: string) {
  const response = await fetch(new URL(path, local.mailpitUrl));
  if (!response.ok) {
    throw new Error(`Mailpit ktheu ${response.status} për ${path}`);
  }
  return (await response.json()) as T;
}

/** Të gjitha emailet që ka marrë një adresë, më i riu i pari. */
export async function emailsTo(address: string): Promise<Email[]> {
  const query = encodeURIComponent(`to:"${address}"`);
  const { messages } = await get<Search>(`/api/v1/search?query=${query}`);

  return Promise.all(
    messages.map(async ({ ID }) => {
      const { Subject, HTML } = await get<Message>(`/api/v1/message/${ID}`);
      const href = /href="([^"]+)"/.exec(HTML)?.[1];
      if (!href) {
        throw new Error(`Emaili "${Subject}" nuk ka link`);
      }
      return { subject: Subject, html: HTML, link: new URL(href.replaceAll('&amp;', '&')) };
    }),
  );
}

/** Lexon token-in dhe llojin nga pjesa pas "#", siç do ta bëjë faqja /auth/confirm. */
export function readLink({ link }: Email) {
  const params = new URLSearchParams(link.hash.slice(1));
  return { token_hash: params.get('token_hash') ?? '', type: params.get('type') };
}
