import type { TranslationKey } from '@family-tree/shared';
import { type ComponentProps, type ReactNode, useId } from 'react';
import { useTranslation } from 'react-i18next';

interface FieldFrameProps {
  label: string;
  hint?: string | undefined;
  error?: TranslationKey | undefined;
}

/** Etiketa dhe shënimi i një fushe. Një gabim zë vendin e udhëzimit. */
function FieldFrame({
  label,
  hint,
  error,
  children,
}: FieldFrameProps & {
  children: (props: {
    id: string;
    'aria-invalid': true | undefined;
    'aria-describedby': string | undefined;
  }) => ReactNode;
}) {
  const { t } = useTranslation();
  const id = useId();
  const note = error ? t(error) : hint;

  return (
    <div>
      <label htmlFor={id} className="font-medium">
        {label}
      </label>
      {children({
        id,
        'aria-invalid': error ? true : undefined,
        'aria-describedby': note ? `${id}-note` : undefined,
      })}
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

const boxStyle =
  'mt-1.5 w-full rounded-lg border border-stone-400 bg-white px-3 aria-invalid:border-red-700';

export function Field({
  label,
  hint,
  error,
  ...input
}: FieldFrameProps & ComponentProps<'input'> & { name: string }) {
  return (
    <FieldFrame label={label} hint={hint} error={error}>
      {(props) => <input {...props} className={`h-12 ${boxStyle}`} {...input} />}
    </FieldFrame>
  );
}

export function TextArea({
  label,
  hint,
  error,
  ...textArea
}: FieldFrameProps & ComponentProps<'textarea'> & { name: string }) {
  return (
    <FieldFrame label={label} hint={hint} error={error}>
      {(props) => <textarea {...props} rows={5} className={`py-2 ${boxStyle}`} {...textArea} />}
    </FieldFrame>
  );
}

export function Select({
  label,
  hint,
  error,
  options,
  ...select
}: FieldFrameProps &
  ComponentProps<'select'> & { name: string; options: { value: string; label: string }[] }) {
  return (
    <FieldFrame label={label} hint={hint} error={error}>
      {(props) => (
        <select {...props} className={`h-12 ${boxStyle}`} {...select}>
          {options.map((option) => (
            <option key={option.value} value={option.value}>
              {option.label}
            </option>
          ))}
        </select>
      )}
    </FieldFrame>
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
