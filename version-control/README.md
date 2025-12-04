# Version Control for SRE

This directory contains Git hooks, workflows, and automation scripts for maintaining code quality and security in SRE repositories.

## Files

### Git Hooks
- **`pre-commit-hook.sh`**: Validates commits for security, syntax, and best practices
- **`setup-git-hooks.sh`**: Installs all Git hooks in the current repository
- **`branch-protection.sh`**: Configures GitHub branch protection rules

### Configuration
- **`.gitignore`**: Comprehensive gitignore for SRE projects (secrets, build artifacts, etc.)

## Setup

1. **Install Git hooks:**
   ```bash
   ./setup-git-hooks.sh
   ```

2. **Configure branch protection (GitHub):**
   ```bash
   ./branch-protection.sh -r "your-org/repo-name" -t "your-github-token"
   ```

## Pre-commit Checks

The pre-commit hook automatically validates:
- ✅ No secrets or sensitive data
- ✅ No large files (>50MB)
- ✅ Valid YAML syntax
- ✅ Valid JSON syntax

## Commit Message Format

Uses conventional commit format:
```
<type>[optional scope]: <description>

feat(monitoring): add Prometheus alerts for high CPU
fix(k8s): resolve deployment rollback issues
docs: update runbook procedures
```

Valid types: `feat`, `fix`, `docs`, `style`, `refactor`, `test`, `chore`, `perf`, `ci`, `build`, `revert`