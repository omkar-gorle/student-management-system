# Operating Systems Concepts

- File management: `src/file_manager.sh` creates structured storage and uses temporary files and atomic replacement.
- Permissions: `install.sh` sets data and log permissions to `600`.
- Process management: `src/process_manager.sh` starts, identifies, checks, waits for, and terminates report processes.
- Signals and traps: `main.sh` traps SIGINT, SIGTERM, and EXIT and removes temporary files/processes.
- Pipes and redirection: reports and utilities use `awk`, `sort`, pipes, and redirection.
- File locking: `with_lock` uses `flock` on a lock file to serialize writes.
- Backups: `tar` archives data, logs, and configuration for backup and restore.
- Cron: schedule `bash ./main.sh`-dependent scripts carefully; the application does not require cron.
