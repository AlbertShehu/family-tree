import type { TranslationKey } from '@family-tree/shared';
import { type ComponentProps, type ReactNode, useId } from 'react';
import { useTranslation } from 'react-i18next';

interface FieldProps extends ComponentProps<'input'> {
  name: string;
  label: string;
  hint?: string;
  error?: TranslationKey | undefined;
}

export function Field({ label, hint, error, ...input }: FieldProps) {
  const { t } = useTranslation();
  const id = useId();
  const note = error ? t(error) : hint;

  return (
    <div>
      <label htmlFor={id} className="font-medium">
        {label}
      </label>
      <input
        id={id}
        aria-invalid={error ? true : undefined}
        aria-describedby={note ? `${id}-note` : undefined}
        className="mt-1.5 h-12 w-full rounded-lg border border-stone-400 bg-white px-3 aria-invalid:border-red-700"
        {...input}
      />
      {note && (
        <p
          id={`${id}-note`}
          className={`mt-1.5 text-sm ${error ? 'text-red-800' : 'text-stone-600'}`}
        >
          {note}
        </p>
      )}
    </div>
  );
}

interface FormErrorProps {
  error: TranslationKey | null;
  children?: ReactNode;
}

export function FormError({ error, children }: FormErrorProps) {
  const { t } = useTranslation();

  return (
    error && (
      <p role="alert" className="rounded-lg border border-red-300 bg-red-50 p-3 text-red-800">
        {t(error)} {children}
      </p>
    )
  );
}

export function SubmitButton({
  pending,
  children,
}: ComponentProps<'button'> & { pending: boolean }) {
  return (
    <button
      type="submit"
      disabled={pending}
      className="h-12 w-full rounded-lg bg-emerald-800 px-4 font-semibold text-white hover:bg-emerald-900 disabled:opacity-60"
    >
      {children}
    </button>
  );
}
