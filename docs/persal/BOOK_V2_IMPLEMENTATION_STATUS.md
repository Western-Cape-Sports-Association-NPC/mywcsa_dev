# WCSA PERSAL — Book v2.0 implementation record

**Binding source:** `WCSA-ICT-STD-001`, version 2.0, 25 December 2026  
**Application:** MyWCSA GovApps `/persal`  
**Repository:** `Western-Cape-Sports-Association-NPC/mywcsa_dev`  
**Database:** Supabase project `MyWCSA GovApps`  
**Build branch:** `feature/persal-book-v2-20261225`

## Implemented in this branch

- Reworked the PERSAL navigation into the eight numbered functions in the binding book: Establishment, Personnel, Leave, Remuneration, Payroll, Self-service (WorkHub), Reports and Administration.
- Added the function code to module headers and tab navigation. The PERSAL home screen uses `0.0`.
- Added the Book v2 field definitions for the numbered function tabs.
- Updated the PERSAL visual tokens and shell toward the required WCSA navy, lavender, gold, green, red, ink, slate, mist and white palette; Montserrat headings, Open Sans body text and JetBrains Mono codes; four-pixel flag stripe; mobile navigation.
- Added the Payroll module to the existing PERSAL case workflow and limited its module workspace to Finance and Executive.
- Added an additive Supabase migration for the v2 data structures: units, salary levels, posts, appointments, encrypted identity/bank columns, pay items, leave, claims, payroll runs, payslips, approvals, settings, roles and the append-only audit log.
- The migration enables RLS across PERSAL tables, removes direct `anon` and `authenticated` table access, keeps trusted server access on `service_role`, adds audit triggers, blocks deletion of employees/payroll runs/payslips, and locks released payroll runs and final payslips.
- New employee records receive an eight-digit `persal_no` from a database sequence and Luhn check digit, using the first appointment date for the year component. Existing employee rows are not rewritten or backfilled.
- An approved `Appoint employee` case can create the employee and appointment only when the linked post is funded and vacant and an effective salary level/notch is configured.
- The GovApps launcher now includes the PERSAL tile for staff discovery. It remains locked unless the user's verified PERSAL identity and active access-register entry authorise the application.

## Existing controls retained

- PERSAL access is not granted by a launcher tile or generic staff-app grant.
- Direct `/persal` access remains protected by the existing verified Microsoft Entra subject + issuer mapping and active PERSAL workspace membership.
- The current PERSAL access register has no enabled, verified identity mappings. No official was enabled by this branch.
- Existing employee records are preserved. The v2 migration is additive and has not been applied to the production Supabase project.
- The Supabase service-role key remains server-only.

## Deliberately not seeded or enabled

- No test employees or payroll records have been inserted into production.
- No 2027 salary rows have been invented. The source schedule lists post salaries, but the mapping of posts to salary levels/notches still needs to be confirmed before those rows can be loaded.
- Leave entitlement values remain empty until HR confirms BCEA and WCSA policy values.
- PAYE, UIF ceilings, pension/medical rules and other effective-dated statutory rates are not hard-coded or seeded without an approved rate source.
- No real payroll has been calculated, approved, released, reversed, or paid by this branch.

## Remaining build and verification work

1. Complete transactional CRUD for units, posts, salary levels, employee maintenance, movements, terminations, leave balances, pay items, bank verification and claims. The generic case workbench is not a substitute for these operational data screens.
2. Implement the payroll calculation engine using approved effective-dated tax, UIF, pension, medical and benefit settings; calculate into preview only.
3. Implement independent Finance approval, bank-file generation, final PDF payslips, reversal/correction runs and reconciliation.
4. Complete WorkHub self-service for payslips, leave and IRP5 / IT3(a), plus no-amount WhatsApp notifications.
5. Implement the required EMP201 / EMP501 / UIF and leave-liability reports.
6. Complete role-to-workspace mapping, unit-scoped supervisor approvals, encryption/decryption service integration, private signed upload URLs, audit export and automated security tests.
7. Add the chapter 16 test-only seed dataset and run the full acceptance checklist in an isolated development database.
8. Review the migration and preview build before any production rollout.

## Release gate

This branch is not a production payroll release. The migration is staged in Git only; it has not been run against the live Supabase project. The binding book requires Thimna Ngalo's approval before deployment of any change touching live payroll. Do not promote or apply the migration until that approval and the remaining acceptance tests are complete.
