import { type ReactNode, useCallback } from 'react';
import { useParams } from 'react-router';
import { readTreePerson, type TreePerson } from '../lib/persons.ts';
import { LoadTree } from './load-tree.tsx';

/** Lexon trungun dhe personin e adresës (:id dhe :personId). */
export function LoadPerson({
  children,
}: {
  children: (data: TreePerson, reload: () => Promise<void>) => ReactNode;
}) {
  const { personId = '' } = useParams();
  const read = useCallback((treeId: string) => readTreePerson(treeId, personId), [personId]);

  // Me key, një person tjetër nuk shfaqet kurrë me të dhënat e të mëparshmit
  return (
    <LoadTree key={personId} read={read}>
      {children}
    </LoadTree>
  );
}
