# Git Workflow Guide

This project uses git for version control. All changes are tracked and can be reverted if needed.

---

## Current Status

✅ **Git repository initialized**
✅ **Initial commit created** (Phases 1-3)
- Commit hash: `8343f83`
- 29 files tracked
- 7,904 lines of code

---

## Git Workflow

### Making Changes

When working on the project, follow this workflow:

1. **Make your changes** (edit files, create new files, etc.)

2. **Check status**:
   ```bash
   git status
   ```
   This shows what files have changed.

3. **Stage changes**:
   ```bash
   # Stage all changes
   git add .

   # Or stage specific files
   git add src/python/new_file.py
   ```

4. **Commit changes**:
   ```bash
   git commit -m "Descriptive message about what changed"
   ```

5. **View history**:
   ```bash
   git log --oneline
   ```

---

## Common Git Commands

### Viewing Changes

```bash
# See what changed in working directory
git status

# See detailed changes (diff)
git diff

# See staged changes
git diff --staged

# View commit history
git log --oneline --graph --decorate

# View specific commit
git show <commit-hash>
```

### Committing Changes

```bash
# Stage and commit all changes
git add . && git commit -m "Your message"

# Amend last commit (if you forgot something)
git commit --amend -m "Updated message"

# View what will be committed
git diff --staged
```

### Reverting Changes

```bash
# Discard changes in working directory (CAREFUL!)
git checkout -- <file>

# Unstage a file (keep changes)
git reset HEAD <file>

# Revert to a previous commit (create new commit)
git revert <commit-hash>

# Hard reset to previous commit (DANGEROUS - loses changes!)
git reset --hard <commit-hash>
```

### Branches (for experimental work)

```bash
# Create new branch
git branch feature-name

# Switch to branch
git checkout feature-name

# Create and switch in one command
git checkout -b feature-name

# List branches
git branch -a

# Merge branch into current branch
git merge feature-name

# Delete branch
git branch -d feature-name
```

---

## Recommended Commit Strategy

### When to Commit

✅ **Commit frequently**:
- After completing a feature
- After fixing a bug
- Before trying something experimental
- At the end of each work session
- After each phase/stage completion

✅ **Good commit messages**:
```bash
# Format: <type>: <description>

# Examples:
git commit -m "feat: Add WACC calculation with Fama-French factors"
git commit -m "fix: Correct debt schedule interest rate calculation"
git commit -m "docs: Update testing guide with troubleshooting"
git commit -m "refactor: Simplify integrity check tolerance logic"
git commit -m "test: Add reference case for PAAS ticker"
```

### Commit Message Types

- `feat`: New feature
- `fix`: Bug fix
- `docs`: Documentation changes
- `style`: Code style changes (formatting, no logic change)
- `refactor`: Code refactoring
- `test`: Adding or updating tests
- `chore`: Maintenance tasks

---

## Milestone Commits

I will create milestone commits at key points:

- ✅ **Phase 1 Complete**: Initial commit (core infrastructure)
- ✅ **Phase 2 Complete**: Data extraction
- ✅ **Phase 3 Complete**: Schedules & integrity
- ⏳ **Phase 4 Complete**: Projection assumptions (coming next)
- ⏳ **Phase 5 Complete**: Valuation & stress testing
- ⏳ **Phase 6 Complete**: Quarto reporting
- ⏳ **v1.0 Release**: Full implementation complete

---

## Viewing Project History

### See what was changed in each phase

```bash
# View all commits
git log --oneline

# View detailed commit with files changed
git show <commit-hash>

# View changes to specific file over time
git log -p -- src/python/wrds_client.py

# View file at specific commit
git show <commit-hash>:src/python/wrds_client.py
```

### Compare versions

```bash
# Compare current version to previous commit
git diff HEAD~1

# Compare two commits
git diff <commit1> <commit2>

# Compare specific file between commits
git diff <commit1> <commit2> -- src/python/utils.py
```

---

## Reverting to Previous Version

### Option 1: Soft revert (recommended)

Create a new commit that undoes changes:

```bash
# Revert to a specific commit (keeps history)
git revert <commit-hash>
```

### Option 2: View old version without changing current

```bash
# Checkout old version temporarily
git checkout <commit-hash>

# Look around, test things...

# Return to latest version
git checkout master
```

### Option 3: Hard reset (DANGEROUS)

⚠️ **WARNING**: This deletes all changes after the specified commit!

```bash
# Reset to specific commit (loses all later changes)
git reset --hard <commit-hash>

# Only do this if you're SURE you want to lose changes
```

---

## Working with Remote Repository (GitHub, GitLab, etc.)

If you want to push to a remote repository:

### Setup Remote

```bash
# Add remote repository
git remote add origin <repository-url>

# Verify remote
git remote -v
```

### Push Changes

```bash
# Push to remote
git push -u origin master

# Push subsequent changes
git push
```

### Pull Changes

```bash
# Get latest changes from remote
git pull origin master
```

---

## Ignoring Files

The `.gitignore` file already includes:

- ✅ `.env` (credentials - never commit!)
- ✅ `output/` (model outputs)
- ✅ `checkpoints/` (checkpoint artifacts)
- ✅ `*.log` (log files)
- ✅ `__pycache__/` (Python cache)
- ✅ `.Rhistory` (R history)

If you need to ignore additional files:

```bash
# Edit .gitignore
echo "my_secret_file.txt" >> .gitignore
git add .gitignore
git commit -m "chore: Update gitignore"
```

---

## Recovering from Mistakes

### "I committed the wrong files!"

```bash
# Undo last commit, keep changes
git reset --soft HEAD~1

# Fix what you need to fix
git add <correct-files>
git commit -m "Correct commit message"
```

### "I need to go back to yesterday's version!"

```bash
# Find yesterday's commit
git log --since="yesterday" --oneline

# Create branch from that commit
git checkout -b recovery-branch <commit-hash>

# Test to make sure it's what you want

# If good, merge back
git checkout master
git merge recovery-branch
```

### "I accidentally deleted a file!"

```bash
# Restore from last commit
git checkout HEAD -- <filename>

# Restore from specific commit
git checkout <commit-hash> -- <filename>
```

---

## Git Aliases (Optional Time-Savers)

Add to `~/.gitconfig`:

```ini
[alias]
    st = status
    co = checkout
    br = branch
    ci = commit
    unstage = reset HEAD --
    last = log -1 HEAD
    visual = log --oneline --graph --decorate --all
    amend = commit --amend --no-edit
```

Then use:
```bash
git st          # instead of git status
git co master   # instead of git checkout master
git visual      # pretty log graph
```

---

## Best Practices

✅ **DO**:
- Commit frequently
- Write clear commit messages
- Review changes before committing (`git diff`)
- Use branches for experimental features
- Keep commits focused (one logical change per commit)

❌ **DON'T**:
- Commit credentials or API keys
- Commit large output files
- Make massive commits with unrelated changes
- Use `git reset --hard` without backing up
- Commit broken code (test first!)

---

## Quick Reference

| Task | Command |
|------|---------|
| Check status | `git status` |
| Stage all changes | `git add .` |
| Commit | `git commit -m "message"` |
| View history | `git log --oneline` |
| Undo last commit (keep changes) | `git reset --soft HEAD~1` |
| Discard file changes | `git checkout -- <file>` |
| Create branch | `git checkout -b branch-name` |
| Compare versions | `git diff <commit1> <commit2>` |

---

## Current Commit

```
commit 8343f83
Author: Financial Modeling Fall 2026 <assa@yu.edu>
Date: 2026-05-16

Initial commit: Phases 1-3 complete

- Phase 1: Core infrastructure
- Phase 2: Data extraction
- Phase 3: Schedules & integrity checks

29 files, 7,904 lines of code
```

This is your baseline. All future changes will be tracked relative to this commit.

---

## Next Commits

As we continue development, I will create commits for:

1. **Phase 4 start**: When we begin projection assumptions
2. **Phase 4 complete**: When assumptions + methods are done
3. **Phase 5 start**: When we begin valuation
4. **Phase 5 complete**: When DCF + sensitivity is done
5. **Phase 6 complete**: When Quarto reporting is done
6. **Testing complete**: When reference cases pass
7. **v1.0 release**: When documentation is finalized

Each commit will include a descriptive message and list of changes.

---

## Questions?

- **View this guide**: `cat GIT_WORKFLOW.md`
- **Git help**: `git help <command>`
- **Git docs**: https://git-scm.com/docs

Ready to continue development with version control! 🚀
