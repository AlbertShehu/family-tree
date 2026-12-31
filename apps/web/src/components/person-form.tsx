import {
  genders,
  type LifeStatus,
  lifeStatuses,
  type PersonForm as PersonFormData,
  personSchema,
  type TranslationKey,
} from '@family-tree/shared';
import { type ReactNode, useState } from 'react';
import { useTranslation } from 'react-i18next';
import type { PersonDetails } from '../lib/persons.ts';
import { useForm } from '../lib/use-form.ts';
import { Field, FormError, Select, SubmitButton, TextArea } from './form.tsx';
import { PartialDateFields } from './partial-date-fields.tsx';

interface PersonFormProps {
  /** Personi që ndryshohet. Pa të, formulari është bosh. */
  person?: PersonDetails;
  submit: string;
  onSave: (data: PersonFormData) => Promise<TranslationKey | null>;
  /** Shfaqet mbi butonin, p.sh. detajet e një konflikti. */
  children?: ReactNode;
}

export function PersonForm({ person, submit, onSave, children }: PersonFormProps) {
  const { t } = useTranslation();
  const { errors, formError, pending, onSubmit } = useForm(personSchema, onSave);
  const [lifeStatus, setLifeStatus] = useState<LifeStatus>(person?.lifeStatus ?? 'UNKNOWN');

  const text = (name: 'birthLastName' | 'fatherName' | 'llagap' | 'birthPlace') => (
    <Field
      name={name}
      autoComplete="off"
      defaultValue={person?.[name] ?? ''}
      label={t(`persons.fields.${name}`)}
      error={errors[name]}
    />
  );
  const longText = (name: 'biography' | 'personalHistory' | 'notes') => (
    <TextArea
      name={name}
      defaultValue={person?.[name] ?? ''}
      label={t(`persons.fields.${name}`)}
      error={errors[name]}
    />
  );

  return (
    <form onSubmit={onSubmit} noValidate className="mt-6 space-y-5">
      <Field
        name="firstName"
        autoComplete="off"
        defaultValue={person?.firstName ?? ''}
        label={t('persons.fields.firstName')}
        hint={t('persons.form.nameHint')}
        error={errors.firstName}
      />
      <Field
        name="lastName"
        autoComplete="off"
        defaultValue={person?.lastName ?? ''}
        label={t('persons.fields.lastName')}
        hint={t('persons.form.lastNameHint')}
        error={errors.lastName}
      />
      {text('birthLastName')}
      {text('fatherName')}
      {text('llagap')}
      <Field
        name="nameVariants"
        autoComplete="off"
        defaultValue={person?.nameVariants.join(', ')}
        label={t('persons.fields.nameVariants')}
        hint={t('persons.form.nameVariantsHint')}
        error={errors.nameVariants}
      />
      <Select
        name="gender"
        defaultValue={person?.gender ?? 'UNKNOWN'}
        options={genders.map((value) => ({ value, label: t(`persons.genders.${value}`) }))}
        label={t('persons.fields.gender')}
        error={errors.gender}
      />
      <Select
        name="lifeStatus"
        value={lifeStatus}
        onChange={(event) => setLifeStatus(event.target.value as LifeStatus)}
        options={lifeStatuses.map((value) => ({
          value,
          label: t(`persons.lifeStatuses.${value}`),
        }))}
        label={t('persons.fields.lifeStatus')}
        error={errors.lifeStatus}
      />
      <PartialDateFields
        name="birth"
        legend={t('persons.fields.birth')}
        date={person?.birth}
        error={errors.birthYear}
      />
      {text('birthPlace')}
      <PartialDateFields
        name="death"
        legend={t('persons.fields.death')}
        date={person?.death}
        error={errors.deathYear}
        // Një datë vdekjeje do të thotë që personi ka vdekur
        onYearChange={(year) => year && setLifeStatus('DECEASED')}
      />
      {longText('biography')}
      {longText('personalHistory')}
      {longText('notes')}
      <FormError error={formError} />
      {children}
      <SubmitButton pending={pending}>{submit}</SubmitButton>
    </form>
  );
}
