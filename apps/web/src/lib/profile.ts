import type { Language, TranslationKey } from '@family-tree/shared';
import { createContext, useCallback, useContext, useEffect, useState } from 'react';
import { type ApiResult, callApi } from './api.ts';
import { connectedSupabase } from './supabase.ts';

export interface Profile {
  displayName: string;
}

/** Profili im, ose null kur nuk është plotësuar ende. */
async function readProfile(): Promise<ApiResult<Profile | null>> {
  const { data, error } = await callApi(connectedSupabase().rpc('my_profile'));
  if (error) {
    return { error };
  }

  const [row] = data;
  return { data: row ? { displayName: row.display_name } : null };
}

export async function completeProfile(form: {
  displayName: string;
  language: Language;
  confirmsAge: boolean;
}): Promise<TranslationKey | null> {
  const { error } = await callApi(
    connectedSupabase().rpc('complete_profile', {
      p_display_name: form.displayName,
      p_language: form.language,
      p_confirms_age: form.confirmsAge,
    }),
  );

  // Profili u plotësua ndërkohë, p.sh. në një skedë tjetër. Leximi i radhës e hap aplikacionin.
  return error && error !== 'errors.profile_exists' ? error : null;
}

export async function updateDisplayName(displayName: string): Promise<TranslationKey | null> {
  const { error } = await callApi(
    connectedSupabase().rpc('update_display_name', { p_display_name: displayName }),
  );
  return error ?? null;
}

export type ProfileState =
  | { status: 'loading' }
  | { status: 'failed'; error: TranslationKey }
  | { status: 'ready'; profile: Profile | null };

const toState = ({ data, error }: ApiResult<Profile | null>): ProfileState =>
  error ? { status: 'failed', error } : { status: 'ready', profile: data ?? null };

export function useProfileState() {
  const [state, setState] = useState<ProfileState>({ status: 'loading' });

  useEffect(() => {
    void readProfile().then((result) => setState(toState(result)));
  }, []);

  const reload = useCallback(async () => setState(toState(await readProfile())), []);

  const setProfile = useCallback((profile: Profile) => setState({ status: 'ready', profile }), []);

  return { state, reload, setProfile };
}

/** Lexon përsëri profilin pas një ndryshimi. */
export const ReloadProfileContext = createContext<() => Promise<void>>(() => Promise.resolve());

export const useReloadProfile = () => useContext(ReloadProfileContext);

export interface Account {
  userId: string;
  email: string;
  profile: Profile;
  setProfile: (profile: Profile) => void;
}

/** Llogaria e kyçur me profil të plotësuar. Është null te faqet jashtë aplikacionit. */
export const AccountContext = createContext<Account | null>(null);

export const useAccount = () => useContext(AccountContext);
