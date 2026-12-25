import { Trans, useTranslation } from 'react-i18next';
import { useNavigate, useParams } from 'react-router';
import { ConfirmPage } from '../components/confirm-page.tsx';
import { LoadTree } from '../components/load-tree.tsx';
import { readTreeMembers, removeRefusal, revokeViewer, type TreeMembers } from '../lib/members.ts';

export function RemoveMember({ tree, members, userId }: TreeMembers & { userId: string }) {
  const { t } = useTranslation();
  const navigate = useNavigate();
  const member = members.find((one) => one.userId === userId);

  async function remove() {
    const error = await revokeViewer(tree.id, userId);
    if (!error) {
      void navigate(`/trees/${tree.id}/members`, { replace: true });
    }
    return error;
  }

  return (
    <ConfirmPage
      tree={tree}
      title={t('members.remove.title')}
      refusal={removeRefusal(tree, member)}
      question={
        <Trans
          i18nKey="members.remove.question"
          values={{ member: member?.name, tree: tree.name }}
          components={{ strong: <strong className="break-words text-stone-900" /> }}
        />
      }
      submit={t('members.remove.submit')}
      onConfirm={remove}
    />
  );
}

export function RemoveMemberPage() {
  const { userId = '' } = useParams();

  return (
    <LoadTree read={readTreeMembers}>
      {(data) => <RemoveMember {...data} userId={userId} />}
    </LoadTree>
  );
}
