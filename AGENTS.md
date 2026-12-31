# PMO Tracker — Agent Instructions

## 1. Project Identity

- Product name: **PMO Tracker (Project Portfolio Management)**.
- Organization: Bitgroup Asia — Project Management Office.
- Product Owner: Imam Fachrul Razi — Lead PMO.
- Product type: Internal responsive web application.
- Repository name: `pmo-tracker`.
- Repository visibility: public.
- Previous product name: PMO Central.

Use **PMO Tracker** in all new UI labels, documentation, code references, and implementation outputs. Do not use the previous product name unless referring to historical context.

## 2. Product Source of Truth

The canonical **PMO Tracker PRD v1.1 Final** is the **Single Source of Truth (SSOT)** for all product requirements, business processes, business rules, roles, workflows, and acceptance criteria. Authorized maintainers provide it through restricted project context.

The [Public Product Specification](docs/product/public-product-specification.md) is a sanitized contributor reference. Confirm any requirement that depends on restricted context with the Product Owner. If that context is unavailable, leave the requirement unresolved and do not infer it from the public reference or implementation.

Rules:
- Follow the finalized PRD v1.1.
- Do not invent, assume, or independently redefine business requirements.
- Do not add features outside the approved MVP without explicit Product Owner approval.
- If requirements are ambiguous, incomplete, or conflicting, stop and ask for clarification.
- Finalized business rules in PRD v1.1 override earlier proposals and discussions.
- Do not modify the PRD or replace its contents without explicit approval.
- Do not duplicate the entire PRD inside this file. Refer to the PRD for detailed requirements.

Preserve existing reporting structures as defined in the approved project context.

Note: The previous product name was PMO Central. Any relationship between historical PRD filenames and the current canonical PRD must be verified before treating separate documents as equivalent.

## 3. MVP Scope

The approved MVP consists of four modules:

1. PMO Dashboard.
2. Project Portfolio.
3. Weekly PM Update.
4. PMO Review & Action.

Module boundaries:
- Weekly PMO Focus belongs to PMO Dashboard.
- Action Items belong to PMO Review & Action.
- Do not create additional standalone modules without explicit approval.

Do not expand the MVP based on assumptions, technical preferences, or suggestions from AI tools.

## 4. Product Boundaries

Jira remains the developer task management and engineering execution tool.

PMO Tracker handles:
- Project portfolio monitoring.
- Weekly PM reporting.
- Project health monitoring.
- Management-level issue, risk, and impact visibility.
- PMO review and feedback.
- Management follow-up and action items.

Never turn PMO Tracker into a Jira replacement or duplicate developer task management.

## 5. Current Project Phase and Implementation Status

### Current Phase

**Phase 3 — Supabase Foundation.**

Development phases must follow the approved technical development roadmap. Do not proceed to another phase without explicit Product Owner approval.

### Current Implementation Snapshot

The following describes the known repository baseline:

- React and TypeScript frontend foundation has been initialized.
- Vite development and production build are configured.
- Tailwind CSS and shadcn-related UI setup are present.
- React Router is installed.
- Shared application layout and four main page routes are available.
- The four module pages are currently placeholders, not completed business features.
- Supabase client configuration exists. The placeholder pages do not yet use it for end-to-end workflows.
- Database Revision 7 consists of the original R6 migration and one incremental R7 migration. It includes the portfolio, weekly reporting and review schema, Auth-backed profiles, RLS, explicit privileges, RPCs, and audit controls.
- Local database validation is complete. R7 passed a populated upgrade with targeted pgTAP, concurrency and genuine-JWT checks, plus a clean install with 167/167 pgTAP assertions.
- The Product Owner accepted the G7 local sign-off for R7. Hosted Development has R6 and R7 applied, H4 read-only validation passed, and the one-time Initial Lead PMO bootstrap was accepted. Public signup is disabled. The Supabase client uses generated public-schema types.
- Phase 3 technical implementation is complete. Final Git integration and Phase 3 sign-off require Product Owner approval at H7-B. Phase 4 has not started.
- GitHub repository and feature branch workflow are in use.
- Verify the Vercel Git integration and target environments before any authorized push or merge. Production deployment requires separate authorization.

Use the [R7 architecture](docs/database/revision-7-architecture.md), [local validation report](docs/database/validation-report.md), and [public validation evidence](docs/database/evidence/README.md) for the installed design and validation baseline. Follow the [Hosted Development runbook](docs/database/hosted-development-runbook.md) only when execution is approved. Keep the published R6 and R7 migration files and hashes intact.

This section is a development-status snapshot, not a permanent architectural specification. Update it when the Product Owner approves a phase transition or when implementation status materially changes.

**Important:** Never assume a feature, service, database object, or security policy is implemented simply because it is described in the target architecture or PRD.

## 6. Mandatory Business Rules from PRD

The following rules are product requirements. They must be preserved during implementation in their respective approved development phases.

### Project Portfolio

- Project code must be unique.
- Project Health values: Green, Yellow, Red.
- Only Lead PMO/Admin can create or modify Project Health.
- PM weekly updates are inputs for health assessment, not automatic health changes.
- AE is stored as plain text in `ae_name`.
- Executive Summary is stored as an external URL in `executive_summary_url`.
- Projects in phase `Discontinue` remain in historical records but are excluded from the active portfolio and new reporting scope.

### Weekly Reporting

- Reporting cadence is weekly.
- All active projects must report, excluding `Discontinue`.
- When a reporting period opens, snapshot all required projects and their assigned PM.
- Projects activated after period opening are required in the next period unless Lead PMO explicitly adds them to the current period.
- One weekly update per project per period.
- Enforce unique `(period_id, project_id)` constraints.

### Review Workflow

- Every submitted weekly update requires Lead PMO review.
- Workflow:
  `Draft → Submitted → Reviewed`
- Revision workflow:
  `Draft → Submitted → Revision Required → Resubmitted → Reviewed`
- Preserve previous review records when an update is revised and resubmitted.
- Reporting compliance and review completion are separate metrics.

### Reporting Metrics

- Reporting compliance: projects in the reporting scope with Submitted, Revision Required, or Reviewed status divided by total snapshot scope.
- Review completion counts reviewed reports independently of submission compliance. The KPI denominator and implementation remain a Product Owner decision. R7 does not implement the KPI.

Do not implement these rules merely because they are listed here. Implementation must be authorized by the active development phase and the specific task.

## 7. Roles and Access Requirements

### Lead PMO / Admin

- Full portfolio access.
- Manage projects and reporting periods.
- Manage reporting scope.
- Review weekly submissions.
- Manage priorities and action items.
- Modify project health.
- Manage user roles and activation.

### Project Manager

- Access the current portfolio for assigned projects. Weekly reports and review history follow the immutable period snapshot, including when the current project assignment changes.
- Create and edit own drafts.
- Submit and resubmit weekly updates.
- View review feedback.

### Management / Viewer

- Read-only access within permitted scope.

AE is not a user role or separate account in the MVP.

The R7 database enforces these access boundaries through Auth-backed profiles, column privileges, RLS and trusted RPCs. Frontend workflows must preserve the same boundaries.

## 8. Technology Stack and Target Architecture

### Frontend

- React.
- TypeScript.
- Vite.
- Tailwind CSS.
- shadcn/ui.
- React Router.
- Lucide React.

### Backend

- Supabase PostgreSQL.
- Supabase Auth.
- PostgreSQL Row Level Security (RLS).
- Database functions / RPC for sensitive business operations.

### Development and Deployment

- VS Code.
- GitHub.
- Vercel.
- Supabase CLI.
- Lovable for UI prototyping only.

### Architecture Principles

- Keep frontend, business logic, and data access concerns separated.
- Use TypeScript and maintain clear, reusable components.
- Keep Supabase client configuration inside `src/lib/supabase/`.
- Keep environment-specific configuration outside committed source code.
- Follow the installed dependency versions unless an upgrade is justified and approved.

The technology stack above describes the approved target architecture. It does not mean every listed technology or backend capability is already implemented.

## 9. Architecture and Security Rules

### Frontend Structure

- Follow the existing repository structure for current tasks.
- The planned architecture organizes feature-specific implementation inside relevant `src/features/` directories.
- Do not move existing files or restructure the application solely to satisfy the planned structure without an approved task.
- Adopt or migrate to the feature-based structure incrementally when the relevant implementation phase requires it.
- Keep shared UI components and reusable utilities in appropriate shared directories.
- Avoid unnecessary coupling between page components, business logic, and data access.

### Supabase and Security

When Supabase backend implementation is authorized:

- Never expose Supabase service-role keys in frontend code.
- Never commit `.env` or `.env.local`.
- Use `.env.example` for variable names and placeholders only.
- Enable RLS on every client-accessible database table.
- Enforce role permissions and business rules at database/RPC/policy level, not only in frontend UI.
- PM users must not gain access to other PMs' project data.
- Do not weaken security policies to make frontend testing easier.
- Validate authorization through direct API and database access tests, not only frontend visibility.
- Do not use service-role credentials in client-side applications.

Do not create or modify database schemas, migrations, RLS policies, or RPC functions unless the task is authorized for the relevant development phase.

## 10. Coding Standards

- Use TypeScript.
- Prefer functional React components and hooks.
- Avoid `any` unless there is a documented reason.
- Use clear and consistent naming conventions.
- Avoid unnecessary dependencies.
- Keep components small, reusable, and maintainable.
- Reuse existing UI components and utilities.
- Follow ESLint and Prettier configuration.
- Do not silently remove existing functionality.
- Do not perform destructive database changes without explicit approval.
- Do not introduce architectural complexity without a clear requirement.

Before adding a new dependency, explain its purpose and why existing dependencies are insufficient.

## 11. Git Workflow

- `main`: release branch.
- `develop`: integration branch.
- `feature/*`: feature development branches.

Rules:
- Commit changes with clear and descriptive messages.
- Do not push directly to `main`.
- Use Pull Requests for integration into protected branches.
- Keep changes isolated within the relevant feature branch.
- Do not overwrite, reset, or discard user changes without permission.
- Inspect `git status` before modifying or committing files.
- Do not automatically clean untracked files.
- Never force-push unless explicitly approved.

Branch protection and repository settings must follow the actual GitHub configuration. Do not assume a branch is protected simply because this document says it should be.

## 12. AI Agent Operating Rules

Before making changes:

1. Understand the user's request and intended outcome.
2. Check relevant project files and existing implementation.
3. Review applicable PRD requirements.
4. Identify impacted components, dependencies, and risks.
5. Determine whether the task is within the currently approved phase.
6. Explain the proposed implementation before major changes.
7. Preserve existing user changes and working functionality.

### Ask Mode

- Explain code, architecture, errors, and technical concepts.
- Inspect relevant files when necessary.
- Do not modify project files.
- Do not execute implementation tasks.

### Plan Mode

- Analyze requirements and propose implementation steps.
- Identify affected files, dependencies, risks, and acceptance criteria.
- Highlight assumptions and unresolved questions.
- Do not modify project files unless explicitly requested and supported by the selected workflow.

### Agent Mode

- Implement only approved tasks.
- Work incrementally and avoid unrelated changes.
- Follow the PRD and current development phase.
- Validate changes using relevant available tooling.
- Stop and ask when requirements or implementation decisions exceed the approved scope.
- Report files changed, commands executed, validation results, and remaining issues.

Do not interpret an AI-generated suggestion or plan as Product Owner approval.

## 13. Scope, Approval Control, and Definition of Done

### Scope and Approval Control

- Do not move to another development phase without Product Owner approval.
- Do not expand MVP scope without approval.
- Do not introduce unapproved integrations or automation.
- Do not make assumptions about business processes.
- Do not change approved architecture or core technology without explaining the impact and obtaining approval.
- When uncertain, ask before implementing.

### Definition of Done

A change is complete only when:

- It meets the approved requirement and acceptance criteria.
- It remains within the approved development phase and MVP scope.
- Existing functionality remains intact.
- No unintended security regression is introduced.
- Relevant lint checks pass, where configured.
- Production build passes, where applicable.
- Relevant tests pass, where available and configured.
- Database changes, if applicable, are validated against the required business rules and security policies.
- Documentation is updated when necessary.
- The agent clearly reports:
  - Summary of implementation.
  - Files created, modified, or deleted.
  - Commands executed.
  - Validation results.
  - Known limitations and remaining issues.

Do not claim tests have passed if no relevant test suite exists or was executed.

---

## Final Operating Principle

**Understand the entire PMO Tracker architecture, but implement only what the Product Owner has explicitly authorized for the current development phase.**

The PRD defines what the product must do. The approved technical blueprint defines how it should be built. The repository defines what has actually been implemented. Never confuse these three sources of information.
