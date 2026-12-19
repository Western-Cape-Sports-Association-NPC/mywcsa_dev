# PERSAL Management System — Governance and Functional Blueprint

## Status and authority

This is an internal WCSA personnel-management system design. It is not the South African Government's PERSAL platform and must not be represented as DPSA-approved, government-certified, or an official government system without written approval from the competent authority. The Public Service Act, Public Service Regulations, DPSA directives and other public-sector instruments are reference frameworks; WCSA must obtain legal and governance advice to determine which provisions bind the NPC directly, apply contractually, or are adopted as good practice.

## Design objectives

- A complete personnel and establishment management environment, not merely a recruitment page.
- South African public-administration terminology, ZAR currency, South African date/time conventions, local organisational structures and accessible, low-bandwidth interfaces.
- Traceable decisions, separation of duties, least privilege, secure employee records, controlled retention and auditable approvals.
- Clear separation between personnel records, establishment records, payroll/finance records, recruitment records, departmental work queues and system administration.

## Functional domains

1. **Command Centre:** role-specific dashboards, pending work, approvals, alerts, deadlines and management reporting.
2. **Organisational Management:** approved organisational structure, directorates, departments, units, reporting lines and delegations.
3. **Human Resource Planning and Establishment:** establishment register, funded/unfunded posts, post grading, staffing plans, workforce projections, vacancy controls and establishment change history.
4. **Personnel Administration:** employee master index, appointment, contract, onboarding, probation, acting appointments, transfers, promotions, secondments, leave of absence, termination and exit clearance.
5. **Recruitment and Selection:** requisitions, approved posts, advertisements, applications, shortlisting, interview panels, conflict declarations, selection recommendations, approvals, offers and appointment handover.
6. **Employee Relations and Case Management:** labour-relations matters, grievances, disciplinary case records, representation, restricted evidence and case milestones.
7. **Performance and Development:** performance agreements, work plans, reviews, moderation, development plans and training records.
8. **Leave, Attendance and Wellness:** leave applications, balances, attendance exceptions, wellness referrals and benefits administration with strict health-data restrictions.
9. **Remuneration and Finance Controls:** salary administration, allowances, deductions, payroll-cycle oversight, reconciliation and exception reporting. Payment release, banking changes and payroll exports require maker-checker approval and must not be enabled until finance controls and data sources are verified.
10. **Management Information:** headcount, establishment, turnover, vacancy ageing, workforce demographics where lawful, skills, expenditure summaries and controlled exports.
11. **Records and Document Management:** indexed personnel files, document classification, version history, access logs, retention schedules, legal holds, secure disposal and exportable audit evidence.
12. **Governance, Risk and Compliance:** policy register, delegated authority register, statutory/contractual obligation tracker, POPIA/PAIA workflows, risk register, incidents, access reviews and compliance attestations.
13. **Back Office and Identity Administration:** staff identities, roles, workspace membership, shared mailbox delegation, device registration, supervisor approvals, session revocation, audit events and integration monitoring.

## Identity and shared-mailbox sign-in

A department mailbox is a shared resource, not a human identity. Every session must be attributable to a named staff member.

1. The user selects an approved department mailbox.
2. The user selects their own registered staff profile and enters their registered staff email/identifier.
3. The service verifies that the staff profile is active and assigned to that mailbox.
4. A designated supervisor approves the session using the supervisor's own named account and authentication.
5. The system records the staff member, mailbox, supervisor, device, timestamp, session expiry and approval decision.
6. The session receives only the mailbox and application permissions required for the assigned duty.

**Supervisor credential rule:** do not implement one shared permanent password for a supervisor group. A shared password cannot prove which supervisor approved a session, cannot be individually revoked, and makes investigations unreliable. Instead, create a supervisor group with named supervisor accounts and individual credentials. Supervisors can use a password manager or enterprise SSO/passkeys so they do not need to memorise dozens of secrets. A group approval workflow may be presented as one department-level action, but each approval must resolve to a named supervisor.

**Offline mode:** offline mode may permit a device to unlock a limited, previously provisioned Gabweb profile and queue non-sensitive actions for later synchronisation. It must not cache mailbox passwords, service-role secrets, CVs, payroll banking data or unrestricted personnel files. Offline approvals must be device-bound, time-limited, cryptographically verifiable and revalidated when connectivity returns. Actual Microsoft 365 mailbox access and message synchronisation require connectivity.

## Core security and governance controls

- Role-based and attribute-based access, least privilege, separation of duties, formal access granting/review/revocation and quarterly privileged-access reviews.
- Named human accountability; no shared human logins. Department mailboxes remain resource identities.
- Strong authentication for privileged actions; re-authentication for sensitive approvals; session expiry and revocation.
- Server-side authorisation on every request; database row-level security; no privileged database key in browser code.
- Immutable or tamper-evident audit events for reads of sensitive files, exports, approvals, changes, access grants and revocations.
- Maker-checker approval for payroll, bank detail changes, appointments, terminations, bulk exports and other high-impact transactions.
- POPIA purpose limitation, minimisation, accuracy, retention limitation, safeguards and data-subject request workflows; PAIA records and access-request handling where applicable.
- Records-management controls aligned to National Archives and Records Service guidance and endorsed records-management standards, subject to WCSA's applicable records authority and retention schedule.
- Accessibility target WCAG 2.2 AA where feasible, mobile-first layout, keyboard operation, clear labels and low-data performance.
- Security incident reporting, backup/restore testing, business continuity and change management.

## Legislative and standards reference register

The implementation team must maintain a versioned register with the instrument, issuing authority, current version/date, applicability assessment, affected modules, control owner, evidence and next review date. Initial references for legal review:

- Constitution of the Republic of South Africa, 1996 — especially public-administration values and access to information.
- Protection of Personal Information Act 4 of 2013 (POPIA).
- Promotion of Access to Information Act 2 of 2000 (PAIA).
- Public Service Act 103 of 1994 and Public Service Regulations, 2016 (as amended) — applicability to WCSA must be assessed; do not assume the NPC is a public service department.
- DPSA Public Service Information Security Directive and related access-management guidance — reference/adoption subject to applicability assessment.
- DPSA Public Service Handbook and applicable human-resource determinations/directives.
- National Archives and Records Service of South Africa guidance and applicable records-management requirements; assess SANS/ISO 15489, 23081, 15801 and 16175 as relevant.
- GCIS government website common-look-and-feel and accessibility guidance where adopted for public-facing services.
- WCAG 2.2 and applicable South African accessibility requirements.

## Release gates

1. Confirm WCSA's legal status, employment framework, delegations and which public-service instruments are binding versus adopted benchmarks.
2. Approve the HR policy, records classification, retention schedule, POPIA impact assessment and access matrix.
3. Verify every administrator and supervisor identity; do not activate placeholder identities.
4. Complete threat modelling, security review, RLS tests, audit verification, accessibility testing and restore tests.
5. Run a controlled pilot using synthetic or properly authorised test data.
6. Obtain written sign-off from the accountable WCSA authority, HR/Personnel, Finance, ICT/security and Information Officer before production use.

## Implementation sequencing

- Phase 1: identity, department/mailbox register, role and delegation register, audit framework, access review and sign-in wizard.
- Phase 2: organisational structure, establishment, personnel registry, employee document register and recruitment workflow.
- Phase 3: onboarding, contracts, employee movements, leave, performance, training and employee relations.
- Phase 4: finance/payroll controls, management reporting, records retention, integrations and offline-mode hardening.
- Phase 5: independent security, privacy, records, accessibility and legal compliance validation before production approval.
