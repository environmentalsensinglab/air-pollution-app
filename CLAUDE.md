# Instructions for Claude Code

Read `HANDOVER.md` first. It holds the goal, the decisions already made, the roadmap and where the work stands. Then `README.md` for how to run and test.

## Working agreement

- One branch and one pull request per step. Branch from an up-to-date `main` (`git checkout main && git pull`).
- **Never merge, and never push to `main`.** `main` is protected; the owner reviews, tries the change and merges on GitHub.
- At the start of a step, list the owner's own tasks first. Whenever a choice belongs to the owner, ask with concrete options.
- Run the backend and Flutter tests before opening a PR. Check visual changes in the browser, in light and dark, in English and Hebrew.
- Update the roadmap in `HANDOVER.md` at the end of each step.
- Never put secrets (API keys, passwords, tokens, `.env` files) in code, docs, commits or chat. Treat personal details as private.
- Every change to what the app stores must update the privacy policy text in both languages in the same PR.
- All user-facing text exists in English and Hebrew (a parity test enforces it). Hebrew is right-to-left.

## Conventions

- Backend: FastAPI, async SQLAlchemy, Alembic migrations (back up the database before running one).
- Flutter: Provider; the theme lives in `mobile/lib/core/theme/app_theme.dart` (flat, radius 4, hairlines, Rubik typeface).
- The owner usually runs the app on Windows (PowerShell) with four terminals; see `README.md`.
