# Changelog

## 1.1

### Fixed
- **Setup and login prompts were invisible and captured into the stored values.** Prompts were written to stdout, so `$(...)` captured them. The administrator username and password were saved with the prompt text in front, so login could never succeed. Prompts now go to stderr.
- Deactivating a student now disables their login account, not just the student record.
- The failed-login counter now starts again after a lockout expires. Previously one wrong password re-locked the account immediately.
- Ctrl-D at the login prompt no longer loops forever.
- Logging out with Ctrl-D from a dashboard now clears the session.
- `config/app.conf` no longer overrides `REPORT_DIR` with a relative path.
- Teacher mark updates were written without a lock. They now run under the results lock.
- Attendance, enrolment, ID generation and marks checks now run inside the file lock, closing race conditions between concurrent sessions.
- Teacher mark entry now checks that the course is assigned, the exam belongs to the course, and the student is enrolled.
- Password input accepts commas. Only fields stored in CSV reject them.

### Security
- Passwords use salted PBKDF2-SHA256 (200,000 iterations) via `openssl kdf`. Existing SHA-256 hashes are still accepted and are upgraded at the next successful login.
- Student and teacher accounts must change their initial password at first login.
- Student list export is restricted to administrators.
- Backup restore refuses archives that contain paths outside `data/`, `logs/` and `config/app.conf`, including paths with `..`.
- Restore asks for confirmation.
- Exported reports are created with mode `600`.

### Added
- Enrolment validates that the student and course exist and are active. Course assignment validates the teacher. Examinations validate the course and a positive maximum.
- Background report can be checked and stopped from the Reports menu. It is stopped automatically on exit.
- `install.sh` checks for `openssl`.
- Test suite rewritten to run the real functions and `main.sh` end to end (67 checks). The earlier tests re-implemented the logic instead of calling it.

### Changed
- Temporary update files are created in `data/` so the final rename stays on one filesystem.
- Removed unused helpers (`csv_field`, `safe_replace_line`).
