# Installation Guide

## Global Installation (Recommended)

Install the skill as a global command that can be run from any directory:

```bash
# Navigate to project directory
cd /path/to/make_financial_models

# Install in editable mode
pip install -e .

# Verify installation
which financial-model
financial-model --help
```

## Using the Global Command

Once installed, you can run the skill from **any directory**:

```bash
# Run from anywhere
cd ~/Desktop
financial-model SM

# With custom config
financial-model SM --config /path/to/config.yaml

# Auto-approve checkpoints
financial-model SM --checkpoint-approve-all

# Specify output directory
financial-model SM --output-dir ~/models/sm_energy
```

## What Gets Installed

The installation creates:

1. **Global command**: `financial-model` available in your PATH
2. **Package**: `three-statement-model` Python package
3. **Entry point**: Automatic path resolution to project files

## How It Works

When you run `financial-model`:

1. The command resolves the project root directory
2. Changes working directory to project root
3. Ensures all relative paths (schemas, configs, R scripts) work correctly
4. Runs the orchestrator with your specified arguments

## Uninstall

To remove the global command:

```bash
pip uninstall three-statement-model
```

## Alternative: Direct Execution (No Installation)

If you prefer not to install globally, you can still run directly:

```bash
cd /path/to/make_financial_models
python orchestrator.py SM
```

## Verifying Installation

Test the global command:

```bash
# From any directory
cd /tmp

# Run help
financial-model --help

# Should show usage information
```

## Troubleshooting

### Command not found

If `financial-model` is not found, ensure pip's bin directory is in your PATH:

```bash
# macOS/Linux
export PATH="$HOME/Library/Python/3.13/bin:$PATH"

# Or add to ~/.bashrc or ~/.zshrc
echo 'export PATH="$HOME/Library/Python/3.13/bin:$PATH"' >> ~/.zshrc
source ~/.zshrc
```

### Import errors

If you get import errors, ensure you're running from the correct Python environment:

```bash
# Check Python version
python --version  # Should be 3.9+

# Check if package is installed
pip list | grep three-statement-model
```

### Permission denied

On some systems, you may need to use `--user` flag:

```bash
pip install --user -e .
```

## Development Mode

The `-e` (editable) flag means:

- Changes to the code take effect immediately
- No need to reinstall after modifications
- Perfect for development and testing

## Benefits of Global Installation

1. **Convenience**: Run from any directory
2. **Path independence**: No need to track project location
3. **Professional workflow**: Works like standard CLI tools
4. **Educational use**: Students can install once and use anywhere

## Requirements

Before installing, ensure you have:

- Python 3.9+
- R 4.0+
- Quarto 1.4+
- All dependencies from requirements.txt

See [README.md](README.md) for full prerequisites.
