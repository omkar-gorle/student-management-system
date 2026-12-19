# UniManage OS

**UniManage OS** is a Linux-based, terminal-first student management system written in Bash. It provides separate workflows for administrators, teachers, and students while using CSV files for persistent storage and standard Linux utilities for operations.

> Genuine shell scripting project: no web framework, application server, or external database is used.

[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)
[![Language: Bash](https://img.shields.io/badge/Language-Bash-4EAA25.svg)](https://www.gnu.org/software/bash/)
[![Platform: Linux](https://img.shields.io/badge/Platform-Linux-FCC624.svg)](https://ubuntu.com/)
[![Version: 1.1](https://img.shields.io/badge/Version-1.1-blue.svg)](CHANGES.md)

## Table of Contents

- [Overview](#overview)
- [Features](#features)
- [Architecture](#architecture)
- [Operating System Concepts](#operating-system-concepts)
- [Requirements](#requirements)
- [Installation](#installation)
- [Usage](#usage)
- [Roles and Workflows](#roles-and-workflows)
- [Testing](#testing)
- [Project Structure](#project-structure)
- [Security](#security)
- [Documentation](#documentation)
- [Release Notes](#release-notes)
- [Limitations](#limitations)
- [Future Enhancements](#future-enhancements)
- [Reference](#reference)
- [License](#license)

## Overview

UniManage OS manages academic records through a secure, role-based command-line interface. The application demonstrates practical Linux concepts including file permissions, process management, signals, pipes, redirection, concurrency control, backups, and automated testing.

## Features

### Administrator

- Secure administrator setup on first launch
- Student and teacher account management
- Student deactivation also disables the associated login account
- Department, course, and examination management
- Validated teacher assignments and student enrollments
- Academic report generation
- Background report status and stop controls
- Backup creation and secure restoration
- Restricted student-list export
- Password changes and activity logging

### Teacher

- View assigned courses
- Record present, absent, or leave attendance
- Enter and update examination marks
- View course and academic reports
- Change account password
- Marks are accepted only for assigned courses, valid examinations, and enrolled students

### Student

- View personal profile
- View enrolled courses
- View attendance records
- View examination marks
- View academic performance
- Change account password

## Architecture

The application uses a modular Bash design. `main.sh` initializes storage and dispatches authenticated users to role-specific dashboards.

```text
Terminal User
     |
     v
main.sh -> Authentication -> Role Authorization
                              |-- Administrator
                              |-- Teacher
                              `-- Student
                                       |
                                       v
                         CSV Storage + Linux Utilities
```

CSV files are the persistence boundary. Updates use temporary files and atomic replacement where applicable. Shared writes are serialized with `flock`.

## Operating System Concepts

| Concept | Implementation |
|---|---|
| File management | Structured CSV storage and temporary update files |
| File permissions | Sensitive data and logs use restrictive `600` permissions |
| Process management | Background report process creation and PID tracking |
| Signals | `SIGINT`, `SIGTERM`, and `EXIT` cleanup handlers |
| Pipes and redirection | `awk`, `sort`, `grep`, and report output pipelines |
| File locking | `flock` serialization for shared CSV updates |
| Concurrency | Lock files prevent conflicting write operations |
| Backup and restore | Compressed `tar` archives of application data |
| Automation | Optional cron-compatible backup and report workflows |

Detailed explanations are available in [OS Concepts](docs/os_concepts.md).

## Requirements

- Ubuntu or another Linux distribution
- Bash 4 or later
- OpenSSL 3 (`openssl kdf`) for password hashing
- Standard GNU utilities:
  - `awk`
  - `grep`
  - `sed`
  - `sort`
  - `tar`
  - `flock`
  - `ps`
  - `kill`

Optional:

- ShellCheck for static analysis
- Bats or an equivalent Bash testing framework

## Installation

Clone the repository:

```bash
git clone https://github.com/omkar-gorle/student-management-system.git
cd student-management-system
```

Install required packages on Ubuntu:

```bash
sudo apt update
sudo apt install bash coreutils grep sed gawk tar util-linux procps openssl
```

Run the installer:

```bash
bash ./install.sh
```

The installer creates directories and CSV headers, sets executable modes, and applies restricted permissions to sensitive files.

## Usage

Launch the application:

```bash
bash ./main.sh
```

On the first launch, UniManage OS prompts for a unique administrator username and password. No production credentials are shipped with the project.

Use numbered menu options to navigate role-specific workflows. Password input is hidden while entries are being entered.

## Roles and Workflows

### Initial Accounts

Administrator account credentials are created during initial setup.

When an administrator creates a student or teacher, the system generates an ID and a temporary password:

| Role | Username | Initial password |
|---|---|---|
| Student | Generated `STU` ID | `Student123!` |
| Teacher | Generated `TCH` ID | `Teacher123!` |

These credentials must be changed after first login.

### Student Creation

1. Log in as administrator.
2. Open **Students**.
3. Select **Add**.
4. Enter the name, email, and phone number.
5. Record the generated student ID and temporary password.

### Attendance

1. Log in as a teacher.
2. Open **Mark attendance**.
3. Enter a course ID, student ID, date, and status.
4. Duplicate entries for the same student, course, and date are rejected.

### Examination Marks

1. Create an examination as administrator.
2. Log in as the assigned teacher.
3. Enter the exam ID, student ID, and marks.
4. Marks outside the configured maximum are rejected.

## Testing

Run the isolated Bash test suite:

```bash
bash ./tests/run_tests.sh
```

Run syntax validation:

```bash
bash -n main.sh install.sh src/*.sh tests/*.sh
```

Run ShellCheck when available:

```bash
shellcheck main.sh install.sh src/*.sh tests/*.sh
```

The release 1.1 test suite runs 67 checks against the real scripts in a throwaway copy of the project, including `main.sh` driven by piped input, so it never touches your data. It covers setup and login, password handling, lockouts, role workflows, reports, backups, restore validation, and concurrent writes.

Validation should be performed in Ubuntu or WSL to confirm Linux-specific behavior.

## Project Structure

```text
.
├── main.sh
├── install.sh
├── README.md
├── LICENSE
├── CHANGES.md
├── config/
│   └── app.conf
├── src/
│   ├── auth.sh
│   ├── admin.sh
│   ├── teacher.sh
│   ├── student.sh
│   ├── reports.sh
│   ├── file_manager.sh
│   ├── process_manager.sh
│   └── utilities.sh
├── data/
├── logs/
├── backups/
├── reports/
├── tests/
│   └── run_tests.sh
└── docs/
    ├── architecture.md
    ├── os_concepts.md
    ├── installation.md
    └── viva_questions.md
```

## Security

- Passwords are stored as salted PBKDF2-SHA256 hashes (200,000 iterations, a random salt per password)
- Existing SHA-256 password hashes still work and are upgraded automatically at the next login
- Accounts are locked for 15 minutes after 3 failed logins
- Students and teachers must replace their initial password at first login
- Backup restore only accepts archives that contain the application's own data, logs and config paths
- Restore archives are rejected if they contain `..`, absolute paths, directory components, or paths outside `data/`, `logs/`, and `config/app.conf`
- Restore requires administrator confirmation before files are changed
- Exported reports and sensitive user data use mode `600`
- Sensitive CSV and log files use mode `600`
- Application directories use restricted permissions
- Failed login attempts are tracked and accounts can be locked
- Failed-login counters reset after a lockout expires
- Password input is not echoed
- CSV fields reject commas and line breaks
- Password fields accept commas
- User and role checks guard role-specific operations
- Destructive actions require confirmation
- Password values are never written to application logs
- Shared attendance, enrollment, ID generation, and mark operations are serialized with `flock`

PBKDF2 is implemented with `openssl kdf`. A production deployment should still prefer a dedicated password KDF such as Argon2 or bcrypt, and should avoid a per-login `openssl` process argument exposure on shared machines.

## Documentation

- [Architecture](docs/architecture.md)
- [Operating System Concepts](docs/os_concepts.md)
- [Installation](docs/installation.md)
- [Viva Questions](docs/viva_questions.md)

## Release Notes

See [CHANGES.md](CHANGES.md) for the complete UniManage OS 1.1 release notes, including security fixes, race-condition fixes, validation improvements, and testing updates.

## Limitations

- CSV storage is suitable for learning and small deployments, not high-volume production data
- Password hashing is done by an `openssl` child process, so the password can be briefly visible in the process list on shared machines
- CSV values must not contain commas
- Concurrent processes are coordinated by application locking
- ShellCheck and Linux test execution require a Linux environment

## Future Enhancements

- Replace PBKDF2 (via openssl) with Argon2 or bcrypt
- Add per-record audit history
- Add department and user management dashboards
- Add report formats such as PDF or HTML
- Add cron examples and systemd integration
- Enforce teacher access to students in the teacher report view
- Expand automated integration coverage

## Reference

The project was independently rebuilt using concepts and workflows observed in the [student-management-system-shell-script reference repository](https://github.com/rudradcruze/student-management-system-shell-script). It uses a cleaner modular structure and does not reuse or depend on the reference implementation.

## License

This project is licensed under the [MIT License](LICENSE).
