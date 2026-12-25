import sq from '@family-tree/shared/locales/sq.json';
import i18next from 'i18next';
import { initReactI18next } from 'react-i18next';

// Me këtë, një çelës që nuk ekziston te sq.json është gabim i TypeScript-it
declare module 'i18next' {
  interface CustomTypeOptions {
    defaultNS: 'translation';
    resources: { translation: typeof sq };
  }
}

void i18next.use(initReactI18next).init({
  lng: 'sq',
  fallbackLng: false,
  resources: { sq: { translation: sq } },
  // React e bën vetë escape tekstin
  interpolation: { escapeValue: false },
});
