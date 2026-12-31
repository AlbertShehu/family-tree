import {
  certainties,
  type LinkForm as LinkFormData,
  linkSchema,
  linkTypes,
  type TranslationKey,
} from '@family-tree/shared';
import type { ReactNode } from 'react';
import { useTranslation } from 'react-i18next';
import { fullName, type Partner } from '../lib/persons.ts';
import { useForm } from '../lib/use-form.ts';
import { FormError, Select, SubmitButton } from './form.tsx';

interface LinkFormProps {
  /** Lidhja që ndryshohet. Te një lidhje e re, vetëm çifti i propozuar. */
  value: { type?: string | null; certainty?: string | null; unionId: string | null };
  /** Çiftet e prindit. */
  unions: Partner[];
  submit: string;
  onSave: (data: LinkFormData) => Promise<TranslationKey | null>;
  children?: ReactNode;
}

export function LinkForm({ value, unions, submit, onSave, children }: LinkFormProps) {
  const { t } = useTranslation();
  const { errors, formError, pending, onSubmit } = useForm(linkSchema, onSave);

  const unionOptions = [
    { value: '', label: t('persons.link.noUnion') },
    ...unions.map(({ unionId, person }) => ({
      value: unionId,
      label: t('persons.link.withPartner', { name: fullName(person) }),
    })),
  ];
  // Një çift në kosh mbetet i zgjedhur, që një ndryshim tjetër të mos e humbasë grupimin
  if (value.unionId && !unions.some(({ unionId }) => unionId === value.unionId)) {
    unionOptions.push({ value: value.unionId, label: t('persons.link.deletedUnion') });
  }

  return (
    <form onSubmit={onSubmit} noValidate className="mt-6 space-y-5">
      <Select
        name="type"
        defaultValue={value.type ?? ''}
        options={[
          // Lloji zgjidhet gjithmonë me vetëdije, prandaj asnjë nuk është i parazgjedhur
          ...(value.type ? [] : [{ value: '', label: t('persons.link.chooseType') }]),
          ...linkTypes.map((type) => ({ value: type, label: t(`persons.linkTypes.${type}`) })),
        ]}
        label={t('persons.link.type')}
        hint={t('persons.link.typeHint')}
        error={errors.type}
      />
      <Select
        name="certainty"
        defaultValue={value.certainty ?? 'CONFIRMED'}
        options={certainties.map((certainty) => ({
          value: certainty,
          label: t(`persons.certainties.${certainty}`),
        }))}
        label={t('persons.link.certainty')}
        error={errors.certainty}
      />
      {unionOptions.length > 1 && (
        <Select
          name="unionId"
          defaultValue={value.unionId ?? ''}
          options={unionOptions}
          label={t('persons.link.union')}
          hint={t('persons.link.unionHint')}
          error={errors.unionId}
        />
      )}
      <FormError error={formError} />
      {children}
      <SubmitButton pending={pending}>{submit}</SubmitButton>
    </form>
  );
}
