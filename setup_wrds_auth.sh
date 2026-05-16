#!/bin/bash
# Setup WRDS Authentication
# Creates .pgpass file for WRDS PostgreSQL authentication

set -e

echo "=========================================="
echo "WRDS Authentication Setup"
echo "=========================================="
echo ""

# Check for credentials
if [ -f .env ]; then
    source .env
fi

if [ -z "$WRDS_USERNAME" ] || [ -z "$WRDS_PASSWORD" ]; then
    echo "ERROR: WRDS credentials not found in .env"
    echo "Please run: ./setup_credentials.sh first"
    exit 1
fi

# Create .pgpass file
PGPASS_FILE="$HOME/.pgpass"

echo "Creating WRDS .pgpass file..."

# Backup existing .pgpass if it exists
if [ -f "$PGPASS_FILE" ]; then
    echo "Backing up existing .pgpass to .pgpass.backup"
    cp "$PGPASS_FILE" "$PGPASS_FILE.backup"
fi

# WRDS connection string format:
# hostname:port:database:username:password
WRDS_HOST="wrds-pgdata.wharton.upenn.edu"
WRDS_PORT="9737"
WRDS_DB="wrds"

# Create/update .pgpass entry
# Remove any existing WRDS entry
if [ -f "$PGPASS_FILE" ]; then
    grep -v "wrds-pgdata.wharton.upenn.edu" "$PGPASS_FILE" > "$PGPASS_FILE.tmp" || true
    mv "$PGPASS_FILE.tmp" "$PGPASS_FILE"
fi

# Add WRDS entry
echo "$WRDS_HOST:$WRDS_PORT:$WRDS_DB:$WRDS_USERNAME:$WRDS_PASSWORD" >> "$PGPASS_FILE"

# Set proper permissions (PostgreSQL requires this)
chmod 600 "$PGPASS_FILE"

echo "✓ .pgpass file created: $PGPASS_FILE"
echo "✓ Permissions set to 600"
echo ""
echo "WRDS authentication is now configured!"
echo ""
echo "You can now use WRDS without entering credentials."
echo ""
