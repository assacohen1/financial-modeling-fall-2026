# Credentials Setup Guide

This guide explains how to configure your WRDS and Anthropic API credentials for the three-statement model skill.

## Quick Setup (Recommended)

Run the interactive setup script:

```bash
./setup_credentials.sh
```

This will create a `.env` file with your credentials. The file is automatically secured with `chmod 600` and is already in `.gitignore`.

---

## Manual Setup Options

Choose **ONE** of the following methods:

### Option 1: .env File (Recommended)

1. Copy the example file:
   ```bash
   cp .env.example .env
   ```

2. Edit `.env` with your credentials:
   ```bash
   nano .env
   ```

3. Fill in your credentials:
   ```
   WRDS_USERNAME=your_actual_username
   WRDS_PASSWORD=your_actual_password
   ANTHROPIC_API_KEY=your_actual_api_key
   ```

4. Secure the file:
   ```bash
   chmod 600 .env
   ```

**Pros**:
- Convenient for development
- Automatically loaded by orchestrator
- Protected by .gitignore

**Cons**:
- Stored in plain text (ensure proper file permissions)

---

### Option 2: Environment Variables

**Temporary (current session only):**

```bash
export WRDS_USERNAME="your_username"
export WRDS_PASSWORD="your_password"
export ANTHROPIC_API_KEY="your_api_key"

# Then run the model
python orchestrator.py SM
```

**Permanent (add to shell config):**

For **zsh** (macOS default):
```bash
# Edit your .zshrc
nano ~/.zshrc

# Add these lines:
export WRDS_USERNAME="your_username"
export WRDS_PASSWORD="your_password"
export ANTHROPIC_API_KEY="your_api_key"

# Save and reload
source ~/.zshrc
```

For **bash** (Linux/older macOS):
```bash
# Edit your .bashrc
nano ~/.bashrc

# (Add same lines as above)

# Reload
source ~/.bashrc
```

**Pros**:
- Most secure (credentials in shell environment only)
- No files to manage

**Cons**:
- Requires setup on each machine
- Credentials in plain text in shell config file

---

### Option 3: Home Directory File

1. Create credentials file:
   ```bash
   nano ~/.wrds_credentials
   ```

2. Add your credentials:
   ```
   username=your_username
   password=your_password
   ```

3. Secure the file:
   ```bash
   chmod 600 ~/.wrds_credentials
   ```

**Pros**:
- Centralized location for WRDS credentials
- Can be used by multiple projects

**Cons**:
- Only stores WRDS credentials (not Anthropic API key)
- Less secure than environment variables

---

### Option 4: Config File (Development Only)

**⚠️ Warning**: This method stores credentials in your project directory. Use only for development on a secure machine.

1. Create config file:
   ```bash
   nano config/wrds_credentials.yaml
   ```

2. Add credentials:
   ```yaml
   wrds:
     username: your_username
     password: your_password
   ```

3. Secure the file:
   ```bash
   chmod 600 config/wrds_credentials.yaml
   ```

**Note**: This file is in `.gitignore` and won't be committed.

---

## Getting Your Credentials

### WRDS Account

1. Go to [WRDS](https://wrds-www.wharton.upenn.edu/)
2. If you don't have an account, request one through your institution
3. Your username is typically your institutional email
4. Password is set during account creation

**Note**: WRDS access typically requires an institutional subscription (university or company).

### Anthropic API Key

1. Go to [Anthropic Console](https://console.anthropic.com/)
2. Sign up or log in
3. Navigate to "API Keys"
4. Click "Create Key"
5. Copy the key (starts with `sk-ant-...`)

**Note**: The API key is **optional**. If not provided:
- MD&A extraction will be skipped
- The model will still work, but won't have one-time item flags

---

## Testing Your Setup

### Test WRDS Connection

```bash
python -c "
from src.python.wrds_client import WRDSClient
client = WRDSClient()
print('✅ WRDS connection successful!')
client.close()
"
```

### Test Anthropic API

```bash
python -c "
import os
from anthropic import Anthropic
client = Anthropic(api_key=os.environ.get('ANTHROPIC_API_KEY'))
print('✅ Anthropic API key valid!')
"
```

### Test Full Pipeline

```bash
# Run extraction for SM Energy (just Stage 1)
python orchestrator.py SM

# Check if it reaches CP1 checkpoint
# (Should create output/SM/YYYYMMDD_HHMMSS/checkpoints/cp1_mapping/mapping_review.md)
```

---

## Security Best Practices

1. **Never commit credentials** to version control
   - `.env`, `.wrds_credentials`, and `config/wrds_credentials.yaml` are in `.gitignore`

2. **Use file permissions**
   ```bash
   chmod 600 .env
   chmod 600 ~/.wrds_credentials
   ```

3. **Rotate API keys** periodically
   - Anthropic: Generate new key in console, revoke old one

4. **Use environment variables** in production
   - Most secure method
   - Supported by all deployment platforms

5. **Don't share credentials**
   - Each team member should have their own WRDS/Anthropic accounts

---

## Troubleshooting

### "WRDS credentials not found"

**Solution**: Run through setup again:
```bash
./setup_credentials.sh
```

Or verify your chosen method has correct file/variable names.

### "WRDS connection failed"

**Possible causes**:
- Incorrect username/password
- WRDS account inactive or expired
- Institution subscription lapsed
- Network/firewall issues

**Solution**:
1. Verify credentials at [WRDS website](https://wrds-www.wharton.upenn.edu/)
2. Contact WRDS support: wrds@wharton.upenn.edu

### "Anthropic API key invalid"

**Solution**:
1. Check key format (should start with `sk-ant-`)
2. Verify key is active in [Anthropic Console](https://console.anthropic.com/)
3. Generate new key if needed

### MD&A extraction skipped

**Cause**: No Anthropic API key configured

**Solution**:
- This is **optional**. The model will still work.
- To enable: Set `ANTHROPIC_API_KEY` using any method above

---

## Credential Priority

The system checks for credentials in this order:

**WRDS Credentials**:
1. Environment variables (`WRDS_USERNAME`, `WRDS_PASSWORD`)
2. `~/.wrds_credentials` file
3. `config/wrds_credentials.yaml` file

**Anthropic API Key**:
1. Environment variable (`ANTHROPIC_API_KEY`)

**The first valid credential found is used.**

---

## Need Help?

- WRDS issues: wrds@wharton.upenn.edu
- Anthropic API issues: support@anthropic.com
- Skill issues: Create an issue in the project repository
