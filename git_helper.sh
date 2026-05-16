#!/bin/bash
# Git Helper Script
# Quick shortcuts for common git operations

set -e

# Colors
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

echo -e "${BLUE}Git Helper - Three-Statement Model${NC}"
echo ""

# Parse command
case "$1" in
    save)
        # Quick save: stage all, commit with message, show status
        if [ -z "$2" ]; then
            echo "Usage: ./git_helper.sh save \"Your commit message\""
            exit 1
        fi

        echo -e "${YELLOW}Staging changes...${NC}"
        git add .

        echo -e "${YELLOW}Committing...${NC}"
        git commit -m "$2"

        echo ""
        echo -e "${GREEN}✓ Changes saved!${NC}"
        echo ""
        git log --oneline -5
        ;;

    status)
        # Show detailed status
        echo -e "${YELLOW}Repository Status:${NC}"
        echo ""
        git status
        echo ""
        echo -e "${YELLOW}Recent commits:${NC}"
        git log --oneline -5
        ;;

    history)
        # Show commit history
        git log --oneline --graph --decorate --all
        ;;

    diff)
        # Show changes
        if [ -z "$2" ]; then
            echo -e "${YELLOW}Changes in working directory:${NC}"
            git diff
        else
            echo -e "${YELLOW}Changes in: $2${NC}"
            git diff "$2"
        fi
        ;;

    undo)
        # Undo last commit (keep changes)
        echo -e "${YELLOW}Undoing last commit (keeping changes)...${NC}"
        git reset --soft HEAD~1
        echo -e "${GREEN}✓ Last commit undone. Changes still staged.${NC}"
        git status
        ;;

    discard)
        # Discard changes (DANGEROUS)
        if [ -z "$2" ]; then
            echo -e "${YELLOW}⚠️  WARNING: This will discard ALL uncommitted changes!${NC}"
            read -p "Are you sure? Type 'yes' to continue: " confirm
            if [ "$confirm" != "yes" ]; then
                echo "Cancelled."
                exit 0
            fi
            git checkout -- .
            echo -e "${GREEN}✓ Changes discarded.${NC}"
        else
            echo -e "${YELLOW}Discarding changes in: $2${NC}"
            git checkout -- "$2"
            echo -e "${GREEN}✓ File restored.${NC}"
        fi
        ;;

    branch)
        # List or create branch
        if [ -z "$2" ]; then
            echo -e "${YELLOW}Current branches:${NC}"
            git branch -a
        else
            echo -e "${YELLOW}Creating and switching to branch: $2${NC}"
            git checkout -b "$2"
            echo -e "${GREEN}✓ Branch created!${NC}"
        fi
        ;;

    backup)
        # Create backup branch from current state
        BACKUP_NAME="backup-$(date +%Y%m%d-%H%M%S)"
        echo -e "${YELLOW}Creating backup branch: $BACKUP_NAME${NC}"
        git branch "$BACKUP_NAME"
        echo -e "${GREEN}✓ Backup created!${NC}"
        echo ""
        echo "To restore this backup later:"
        echo "  git checkout $BACKUP_NAME"
        ;;

    snapshot)
        # Quick snapshot commit (doesn't require message)
        TIMESTAMP=$(date +"%Y-%m-%d %H:%M:%S")
        echo -e "${YELLOW}Creating snapshot...${NC}"
        git add .
        git commit -m "Snapshot: $TIMESTAMP" || echo "Nothing to commit"
        echo -e "${GREEN}✓ Snapshot created!${NC}"
        ;;

    help|*)
        # Show help
        echo "Usage: ./git_helper.sh <command> [args]"
        echo ""
        echo "Commands:"
        echo "  save \"message\"    - Stage all changes and commit with message"
        echo "  status           - Show detailed status and recent commits"
        echo "  history          - Show commit history graph"
        echo "  diff [file]      - Show changes (all or specific file)"
        echo "  undo             - Undo last commit (keep changes)"
        echo "  discard [file]   - Discard uncommitted changes (CAREFUL!)"
        echo "  branch [name]    - List branches or create new one"
        echo "  backup           - Create timestamped backup branch"
        echo "  snapshot         - Quick commit with timestamp"
        echo "  help             - Show this help"
        echo ""
        echo "Examples:"
        echo "  ./git_helper.sh save \"Add new feature\""
        echo "  ./git_helper.sh status"
        echo "  ./git_helper.sh diff src/python/utils.py"
        echo "  ./git_helper.sh backup"
        echo ""
        ;;
esac
