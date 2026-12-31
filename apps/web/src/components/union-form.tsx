import {
  type TranslationKey,
  type UnionForm as UnionFormData,
  unionSchema,
  unionTypes,
} from '@family-tree/shared';
import type { ReactNode } from 'react';
import { useTranslation } from 'react-i18next';
import { useForm } from '../lib/use-form.ts';
import { FormError, Select, SubmitButton } from './form.tsx';

interface UnionFormProps {
  type: string | null;
  submit: string;
  onSave: (data: UnionFormData) => Promise<TranslationKey | null>;
  children?: ReactNode;
}

export function UnionForm({ type, submit, onSave, children }: UnionFormProps) {
  const { t } = useTranslation();
  const { errors, formError, pending, onSubmit } = useForm(unionSchema, onSave);

  return (
    <form onSubmit={onSubmit} noValidate className="mt-6 space-y-5">
      <Select
        name="type"
        defaultValue={type ?? 'UNKNOWN'}
        options={unionTypes.map((value) => ({ value, label: t(`persons.unionTypes.${value}`) }))}
        label={t('persons.union.type')}
        error={errors.type}
      />
      <FormError error={formError} />
      {children}
      <SubmitButton pending={pending}>{submit}</SubmitButton>
    </form>
  );
}
