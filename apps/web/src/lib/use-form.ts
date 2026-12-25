import { type FieldErrors, type TranslationKey, validate } from '@family-tree/shared';
import { type SubmitEvent, useState } from 'react';

type Schema<T> = Parameters<typeof validate<T>>[0];

/**
 * Kontrollon formularin me skemën dhe pastaj ekzekuton veprimin.
 * Veprimi kthen çelësin e një gabimi, ose null kur gjithçka shkoi mirë.
 * read duhet vetëm kur fushat nuk janë tekst, p.sh. për një kuti që shënohet.
 */
export function useForm<T>(
  schema: Schema<T>,
  action: (data: T) => Promise<TranslationKey | null>,
  read: (form: FormData) => unknown = Object.fromEntries,
) {
  const [errors, setErrors] = useState<FieldErrors>({});
  const [formError, setFormError] = useState<TranslationKey | null>(null);
  const [pending, setPending] = useState(false);

  async function submit(form: HTMLFormElement) {
    const result = validate(schema, read(new FormData(form)));
    setErrors(result.errors ?? {});
    setFormError(null);

    if (result.errors) {
      const [firstField] = Object.keys(result.errors);
      form.querySelector<HTMLInputElement>(`[name="${firstField}"]`)?.focus();
      return;
    }

    setPending(true);
    try {
      setFormError(await action(result.data));
    } catch {
      setFormError('errors.unknown');
    } finally {
      setPending(false);
    }
  }

  return {
    errors,
    formError,
    pending,
    onSubmit: (event: SubmitEvent<HTMLFormElement>) => {
      event.preventDefault();
      if (!pending) {
        void submit(event.currentTarget);
      }
    },
  };
}
