/**
 * Formulari i plotë i një personi, me emrat e parametrave të api.
 * Asnjë fushë nuk mungon, sepse api e refuzon një formular të paplotë.
 */
export function personForm(changes: Record<string, unknown> = {}) {
  return {
    p_first_name: 'Gjon',
    p_last_name: 'Kola',
    p_birth_last_name: null,
    p_father_name: null,
    p_llagap: null,
    p_name_variants: [],
    p_gender: 'MALE',
    p_life_status: 'UNKNOWN',
    p_birth_year: null,
    p_birth_month: null,
    p_birth_day: null,
    p_birth_approximate: false,
    p_birth_place: null,
    p_death_year: null,
    p_death_month: null,
    p_death_day: null,
    p_death_approximate: false,
    p_biography: null,
    p_personal_history: null,
    p_notes: null,
    ...changes,
  };
}
