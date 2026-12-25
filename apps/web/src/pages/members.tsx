import { useTranslation } from 'react-i18next';
import { Link } from 'react-router';
import { BackLink } from '../components/back-link.tsx';
import { ButtonLink } from '../components/button-link.tsx';
import { LoadTree } from '../components/load-tree.tsx';
import { PageTitle } from '../components/page-title.tsx';
import { formatDate } from '../lib/format-date.ts';
import { readTreeMembers, removeRefusal, type TreeMembers } from '../lib/members.ts';
import { useAccount } from '../lib/profile.ts';

export function MemberList({ tree, members }: TreeMembers) {
  const { t } = useTranslation();
  const myId = useAccount()?.userId;

  return (
    <>
      <BackLink to={`/trees/${tree.id}`}>{tree.name}</BackLink>
      <PageTitle title={t('members.title')} />
      <ul className="mt-6 space-y-3">
        {members.map((member) => (
          <li
            key={member.userId}
            className="flex items-center gap-3 rounded-lg border border-stone-300 bg-white px-4 py-3.5"
          >
            <div className="min-w-0 flex-1">
              <p className="font-semibold break-words">
                {member.userId === myId ? t('members.you', { name: member.name }) : member.name}
              </p>
              <p className="text-sm text-stone-600">
                {t('members.details', {
                  role: t(`roles.${member.role}`),
                  date: formatDate(t, member.joinedAt),
                })}
              </p>
            </div>
            {!removeRefusal(tree, member) && (
              <Link
                to={`/trees/${tree.id}/members/${member.userId}/remove`}
                aria-label={t('members.remove.openFor', { name: member.name })}
                className="flex h-11 items-center font-medium text-red-700 underline"
              >
                {t('members.remove.open')}
              </Link>
            )}
          </li>
        ))}
      </ul>
      {/* Pronari i fundit i sheh butonat, dhe faqja e veprimit i shpjegon pse nuk lejohet */}
      {tree.role === 'OWNER' && !tree.deletionDueAt && (
        <ButtonLink to={`/trees/${tree.id}/become-viewer`} variant="secondary">
          {t('members.becomeViewer.title')}
        </ButtonLink>
      )}
      {(tree.role === 'VIEWER' || !tree.deletionDueAt) && (
        <ButtonLink to={`/trees/${tree.id}/leave`} variant="secondary">
          {t('members.leave.title')}
        </ButtonLink>
      )}
    </>
  );
}

export function MembersPage() {
  return <LoadTree read={readTreeMembers}>{(data) => <MemberList {...data} />}</LoadTree>;
}
