# AGENTS.md

Persistent instructions for agents working in this repository.

## Workflow & Autonomy
- Autonomously implement, test, review, commit, push, and integrate completed changes.
- Run required builds, tests, and independent code reviews before merging.
- Keep working until the assigned objective is complete.

## Quality & Release Gate (Permanent Standard)
Successful compilation alone is **not** sufficient for UI or workflow changes. Before considering a release ready:
1. Run all unit, persistence, rotation, and migration tests (`./scripts/verify.sh`).
2. Build Simulator Debug and Device Release (`xcodebuild`, zero errors and zero embedded-binary warnings).
3. Run automated interactive UI tests (`IronlineUITests` via `xcodebuild test`) against an iOS Simulator runtime when available.
4. Capture and inspect actual running screenshots across dark and light modes and key flows (Workout, Routines, Exercise Library, Active Workout, Rest Timer, Summary, History, Progress).
5. Complete an independent code, accessibility, and security review and resolve all Critical/Important findings.
6. Clearly distinguish simulator-verified behavior from features requiring a physical iPhone (e.g., Live Activities hardware Dynamic Island, haptics, real lock-screen notifications, in-place upgrade over V1 data).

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
- Never commit credentials, `.env` files, signing secrets (`DEVELOPMENT_TEAM`), or personal workout data.
- Keep local QA screenshots out of Git unless intentionally curated (ignore `qa_artifacts/` / `*.xcresult/` in `.gitignore`).
