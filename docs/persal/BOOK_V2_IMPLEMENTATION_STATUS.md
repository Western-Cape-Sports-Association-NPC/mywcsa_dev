# WCSA PERSAL — Book v2.0 implementation record

**Binding source:** `WCSA-ICT-STD-001`, version 2.0, 25 December 2026  
**Application:** MyWCSA GovApps `/persal`  
**Repository:** `Western-Cape-Sports-Association-NPC/mywcsa_dev`  
**Database:** Supabase project `MyWCSA GovApps`  
**Build branch:** `feature/persal-book-v2-20261225`

## Implemented in this branch

- Reorganised PERSAL navigation into the eight numbered functions in the binding book: Establishment, Personnel, Leave, Remuneration, Payroll, Self-service (WorkHub), Reports and Administration.
- Added function codes to module headers and tab navigation. PERSAL home uses `0.0`; the retained internal task inbox is not in the main menu.
- Added Book v2 field definitions, finance/executive workspace restrictions for Payroll and WorkHub self-service navigation.
- Applied the WCSA design tokens and typography: navy, lavender, gold, green, red, ink, slate, mist and white; Montserrat headings, Open Sans body text and JetBrains Mono codes; a 4 px flag strip and mobile navigation.
- Updated the GovApps launcher page so the PERSAL tile is discoverable by staff but remains locked unless verified PERSAL access is present.
- Staged additive database migrations for the v2 establishment, personnel, appointments, remuneration, leave, claims, payroll, payslip, approvals, settings, roles and audit structures.
- Added the 8-digit PERSAL number generator: province digit 5, appointment year, sequence and Luhn check digit. New employee inserts receive the number; existing employee rows are not rewritten or backfilled.
- Added an approved-appointment case trigger that only creates an employee against a funded vacant post and an effective salary level/notch.
- Added the official 2027 pay-item codes from the book, effective-dated UIF employee/employer rates (1% each from 2027-01-01), the five-year payroll-retention setting, signed-authority checks for non-statutory deductions, category-specific pension/medical restrictions and a PERSAL Admin exception route.
- Added append-only audit logging with changed-column names while stripping identity, bank, contact, salary, payslip, case-payload and credential values from audit payloads.
- Added a guarded, test-only seed file for 12 fake employees across all five initiatives, five test units, 20 test posts, levels 1–16 and the PR-202701-01 test payroll month. It is not run automatically and must only be used in an isolated development database.

## Existing controls retained

- PERSAL access is not granted by a launcher tile or a generic staff-app grant.
- Direct `/persal` access remains protected by the existing verified Microsoft Entra subject + issuer mapping and active PERSAL workspace membership.
- The current PERSAL access register has no enabled, verified identity mappings. No official was enabled by this branch.
- Existing employee records are preserved. The v2 migrations have not been applied to the production Supabase project.
- The Supabase service-role key remains server-only.

## Deliberately not enabled or still outstanding

- The migration enables RLS and denies direct `anon` / `authenticated` table access. Granular employee-own-row, supervisor-unit, HR, Finance and Auditor RLS policies still need to be completed and tested with the approved identity model.
- Supabase Auth TOTP MFA, 15-minute idle session expiry and `verify_jwt=true` Edge Function deployment controls are not yet implemented.
- No real employee ID or bank account has been collected. The encrypted columns are staged, but the production encryption/decryption service and signed private-upload flow still need implementation.
- The 2027 post salary schedule is not loaded into salary levels because the source does not map each post to a level/notch. Leave entitlements remain unset until HR confirms BCEA and WCSA policy values.
- PAYE tables, UIF ceiling, pension and medical contribution rates, medical tax credits and other statutory values must be confirmed and entered as effective-dated settings before payroll calculation. The pay-item taxable/UIF flags remain unset where the source does not specify the treatment.
- The payroll calculation engine, independent Finance release, bank-file generation, ADV27 PDF payslip, reversal/correction run, bank reconciliation, EMP201 / EMP501 / UIF reporting, leave-liability reporting and WorkHub payslip/IRP5 self-service are not yet production-complete.
- No production payroll has been calculated, approved, released, reversed or paid. No production seed data has been inserted.

## Release gate

The branch has a Vercel preview build; it is not a production payroll release. The database migrations and test seed are staged in Git only. The binding book requires Thimna Ngalo's approval before deploying anything that touches live payroll. Do not promote the preview or apply the migrations to production until the remaining workflow, role, encryption, RLS and acceptance tests are complete and that approval is recorded.
