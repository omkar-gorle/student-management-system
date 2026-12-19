# Architecture

Each module has a focused responsibility. `main.sh` initializes storage and dispatches to role dashboards. Authentication resolves the user's role and prevents unauthorized menu routing.

CSV files are the persistence boundary. Writes use `flock`, temporary files, and `mv` replacement where practical. Sensitive CSV and log files use mode `600`.
