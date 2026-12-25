import * as z from 'zod';
import type { TranslationKey } from './translation-key';

// Pa "new Function", që validimi të punojë edhe me një CSP të rreptë
z.config({ jitless: true });

/** Mesazhi i një gabimi është gjithmonë një çelës përkthimi, kurrë tekst. */
export const message = (key: TranslationKey) => ({ error: key });

export { z };
