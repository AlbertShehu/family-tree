import type { TranslationKey } from '@family-tree/shared';
import { useCallback, useEffect, useState } from 'react';
import type { ApiResult } from './api.ts';

export type LoadState<T> =
  | { status: 'loading' }
  | { status: 'failed'; error: TranslationKey }
  | { status: 'ready'; data: T };

const toState = <T>({ data, error }: ApiResult<T>): LoadState<T> =>
  error ? { status: 'failed', error } : { status: 'ready', data: data as T };

/** Lexon të dhënat e një faqeje. load duhet të mbetet i njëjti funksion mes vizatimeve. */
export function useLoad<T>(load: () => Promise<ApiResult<T>>) {
  const [state, setState] = useState<LoadState<T>>({ status: 'loading' });

  useEffect(() => {
    let current = true;
    void load().then((result) => {
      // Përgjigjja e një faqeje që u mbyll ndërkohë nuk shfaqet
      if (current) {
        setState(toState(result));
      }
    });
    return () => {
      current = false;
    };
  }, [load]);

  const reload = useCallback(async () => setState(toState(await load())), [load]);

  return { state, reload };
}
