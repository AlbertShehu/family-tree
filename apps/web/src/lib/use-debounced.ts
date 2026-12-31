import { useEffect, useState } from 'react';

/** Kthen vlerën vetëm pasi ka mbetur e pandryshuar për një çast. */
export function useDebounced<T>(value: T, delay = 300) {
  const [settled, setSettled] = useState(value);

  useEffect(() => {
    const timer = setTimeout(() => setSettled(value), delay);
    return () => clearTimeout(timer);
  }, [value, delay]);

  return settled;
}
