import { apiErrorKey, type TranslationKey } from '@family-tree/shared';

export type ApiResult<T> =
  { data: T; error?: undefined } | { data?: undefined; error: TranslationKey };

interface ApiResponse<T> {
  data: T | null;
  error: { message: string } | null;
  status: number;
}

/** Kthen përgjigjen e një funksioni të api në të dhëna ose në çelësin e një teksti. */
export async function callApi<T>(request: PromiseLike<ApiResponse<T>>): Promise<ApiResult<T>> {
  const { data, error, status } = await request;

  if (!error) {
    return { data: data as T };
  }
  // supabase-js jep status 0 kur kërkesa nuk arrin te serveri
  if (status === 0) {
    return { error: 'errors.offline' };
  }
  return { error: status === 401 ? 'errors.not_authenticated' : apiErrorKey(error.message) };
}
