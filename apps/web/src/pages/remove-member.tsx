import { Trans, useTranslation } from 'react-i18next';
import { useNavigate, useParams } from 'react-router';
import { BackLink } from '../components/back-link.tsx';
import { ConfirmAction } from '../components/confirm-action.tsx';
import { FormError } from '../components/form.tsx';
import { LoadTree } from '../components/load-tree.tsx';
import { PageTitle } from '../components/page-title.tsx';
import { readTreeMembers, removeRefusal, revokeViewer, type TreeMembers } from '../lib/members.ts';

export function RemoveMember({ tree, members, userId }: TreeMembers & { userId: string }) {
  const { t } = useTranslation();
  const navigate = useNavigate();
  const member = members.find((one) => one.userId === userId);
  const refusal = removeRefusal(tree, member);
  const membersPath = `/trees/${tree.id}/members`;

  async function remove() {
    const error = await revokeViewer(tree.id, userId);
    if (!error) {
      void navigate(membersPath, { replace: true });
    }
    return error;
  }

  return (
    <>
      <BackLink to={membersPath}>{t('members.title')}</BackLink>
      <PageTitle title={t('members.remove.title')}>
        {member && !refusal && (
          <Trans
            i18nKey="members.remove.question"
            values={{ member: member.name, tree: tree.name }}
            components={{ strong: <strong className="break-words text-stone-900" /> }}
          />
        )}
      </PageTitle>
      {refusal ? (
        <div className="mt-6">
          <FormError error={refusal} />
        </div>
      ) : (
        <ConfirmAction
          label={t('members.remove.submit')}
          cancelTo={membersPath}
          onConfirm={remove}
        />
      )}
    </>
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
