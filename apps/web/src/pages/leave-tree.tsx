import { Trans, useTranslation } from 'react-i18next';
import { useNavigate } from 'react-router';
import { ConfirmPage } from '../components/confirm-page.tsx';
import { LoadTree } from '../components/load-tree.tsx';
import { leaveTree, leaveRefusal, readTreeMembers, type TreeMembers } from '../lib/members.ts';

export function LeaveTree({ tree, members }: TreeMembers) {
  const { t } = useTranslation();
  const navigate = useNavigate();

  async function confirm() {
    const error = await leaveTree(tree.id);
    if (!error) {
      void navigate('/', { replace: true });
    }
    return error;
  }

  return (
    <ConfirmPage
      tree={tree}
      title={t('members.leave.title')}
      refusal={leaveRefusal({ tree, members })}
      question={
        <Trans
          i18nKey="members.leave.question"
          values={{ tree: tree.name }}
          components={{ strong: <strong className="break-words text-stone-900" /> }}
        />
      }
      submit={t('members.leave.submit')}
      onConfirm={confirm}
    />
  );
}

export function LeaveTreePage() {
  return <LoadTree read={readTreeMembers}>{(data) => <LeaveTree {...data} />}</LoadTree>;
}
