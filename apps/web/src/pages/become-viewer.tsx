import { Trans, useTranslation } from 'react-i18next';
import { useNavigate } from 'react-router';
import { ConfirmPage } from '../components/confirm-page.tsx';
import { LoadTree } from '../components/load-tree.tsx';
import {
  becomeViewer,
  becomeViewerRefusal,
  readTreeMembers,
  type TreeMembers,
} from '../lib/members.ts';

export function BecomeViewer({ tree, members }: TreeMembers) {
  const { t } = useTranslation();
  const navigate = useNavigate();

  async function confirm() {
    const error = await becomeViewer(tree.id);
    if (!error) {
      void navigate(`/trees/${tree.id}`, { replace: true });
    }
    return error;
  }

  return (
    <ConfirmPage
      tree={tree}
      title={t('members.becomeViewer.title')}
      refusal={becomeViewerRefusal({ tree, members })}
      question={
        <Trans
          i18nKey="members.becomeViewer.question"
          values={{ tree: tree.name }}
          components={{ strong: <strong className="break-words text-stone-900" /> }}
        />
      }
      submit={t('members.becomeViewer.submit')}
      onConfirm={confirm}
    />
  );
}

export function BecomeViewerPage() {
  return <LoadTree read={readTreeMembers}>{(data) => <BecomeViewer {...data} />}</LoadTree>;
}
