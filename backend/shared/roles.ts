// ============================================================================
// Synetheon — what an agent's role means to the team protocol
// ============================================================================
// A role is more than a label. Reviewer-like roles (QA, reviewers, leads, and in
// research teams the editor / 审稿 / 审核 / 评审 roles):
//   • are approved as soon as they signal_done (nobody reviews the reviewer),
//   • get review_request messages when a teammate finishes,
//   • are the ones whose approve() moves a worker to "approved".
// Every other role is a worker and waits for those approvals. The broker, the
// orchestrator and the dashboard all decide this here, so they never disagree.
// ============================================================================

/**
 * Matches reviewer-like roles, English or Chinese. "Lead" is a tech/team lead; a lead writer or
 * lead author writes the text and is reviewed like any other author.
 */
export const REVIEWER_ROLE_RE = /qa|review|test|editor|审|核|主编|评审|lead(?!\s*(writer|author))/i;

export function isReviewerRole(role: string | null | undefined): boolean {
  return !!role && REVIEWER_ROLE_RE.test(role);
}
