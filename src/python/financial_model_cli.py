#!/usr/bin/env python3
"""
Global CLI wrapper for three-statement-model skill

This module provides the entry point for the global 'financial-model' command.
It wraps the orchestrator.py main function and ensures all paths are resolved
correctly regardless of where the command is invoked from.
"""

import sys
import os
from pathlib import Path


def main():
    """
    Main entry point for global financial-model command

    This function:
    1. Resolves the package installation directory
    2. Adds it to sys.path for imports
    3. Imports and runs the orchestrator
    """

    # Get the package root directory
    # When installed, this file is in site-packages/financial_model_cli.py
    # We need to find the actual project root with schemas/, config/, etc.

    # For development (pip install -e .), use the source directory
    current_file = Path(__file__).resolve()

    # Try to find project root by looking for orchestrator.py
    # Start from current file and go up
    project_root = None
    for parent in [current_file.parent, current_file.parent.parent, current_file.parent.parent.parent]:
        orchestrator_path = parent / "orchestrator.py"
        if orchestrator_path.exists():
            project_root = parent
            break

    if project_root is None:
        print("ERROR: Could not locate project root directory", file=sys.stderr)
        print("Please ensure the package is installed correctly", file=sys.stderr)
        sys.exit(1)

    # Add project root to sys.path
    if str(project_root) not in sys.path:
        sys.path.insert(0, str(project_root))

    # Change to project root directory
    # This ensures all relative paths in orchestrator.py work correctly
    os.chdir(project_root)

    # Import and run orchestrator
    try:
        # Import the orchestrator module
        import orchestrator

        # Run the main function
        orchestrator.main()

    except ImportError as e:
        print(f"ERROR: Could not import orchestrator module: {e}", file=sys.stderr)
        print(f"Project root: {project_root}", file=sys.stderr)
        print(f"sys.path: {sys.path}", file=sys.stderr)
        sys.exit(1)
    except Exception as e:
        print(f"ERROR: {e}", file=sys.stderr)
        sys.exit(1)


if __name__ == "__main__":
    main()
