# AGENTS.md

Persistent instructions for agents working in this repository.

## Workflow & Autonomy
- Autonomously implement, test, review, commit, push, and integrate completed changes.
- Run required builds, tests, and independent code reviews before merging.
- Keep working until the assigned objective is complete.

## Git & GitHub Rules
- Only use the GitHub repository `https://github.com/nk-reddy/workout-tracker.git`.
- Independently create feature branches and pull requests for completed changes.
- Commit and push changes automatically without asking each time, when tool permissions allow.
- Review pull requests using dedicated reviewer agents.
- Resolve merge conflicts and fix failing tests autonomously.
- Merge verified feature branches into the development branch (`dev/workout-tracker`).
- Automatically merge verified, stable releases into `main` without requesting approval once required builds, tests, and code reviews pass.
- Keep local and remote branches synchronized.
- Never force push, bypass branch protections, delete branches unexpectedly, change repository settings/permissions, or access other repositories.

## Security & Privacy
- Use the existing repository-specific credential stored in macOS Keychain for GitHub CLI authentication via `GH_TOKEN` when needed; never expose, log, echo, or print the token.
- Never commit credentials, `.env` files, signing secrets, or personal workout data.
