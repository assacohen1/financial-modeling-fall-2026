#!/usr/bin/env python3
"""
Main orchestrator for the three-statement financial model skill.
Manages stage sequencing, checkpoints, and error handling.
"""

import sys
import argparse
import logging
from pathlib import Path
from typing import Dict, Any, Optional, List
import time
import yaml
import json
from datetime import datetime
import os

# Load .env file if it exists
try:
    from dotenv import load_dotenv
    env_path = Path(__file__).parent / '.env'
    if env_path.exists():
        load_dotenv(env_path)
        logging.info("Loaded environment variables from .env file")
except ImportError:
    # python-dotenv not installed, skip
    pass

# Add src to path
sys.path.append(str(Path(__file__).parent / 'src' / 'python'))

from utils import (
    load_config,
    merge_configs,
    create_run_timestamp,
    compute_sha256
)


class CheckpointManager:
    """Manage checkpoints with hard-stop and soft-pause behavior."""

    def __init__(self, checkpoint_dir: Path, approved_checkpoints: List[str]):
        """
        Initialize checkpoint manager.

        Args:
            checkpoint_dir: Directory for checkpoint artifacts
            approved_checkpoints: List of checkpoint IDs that have been approved
        """
        self.checkpoint_dir = Path(checkpoint_dir)
        self.checkpoint_dir.mkdir(parents=True, exist_ok=True)
        self.approved_checkpoints = set(approved_checkpoints)
        self.checkpoint_states = {}

    def hard_stop(self, cp_id: str, artifact_path: Path, message: str = "") -> None:
        """
        Hard-stop checkpoint - requires explicit user approval to proceed.

        Args:
            cp_id: Checkpoint ID (e.g., 'cp1', 'cp4')
            artifact_path: Path to checkpoint artifact for review
            message: Additional context message
        """
        # Check if already approved
        if cp_id in self.approved_checkpoints:
            logging.info(f"Checkpoint {cp_id} previously approved, proceeding...")
            return

        # Save checkpoint state
        self.checkpoint_states[cp_id] = {
            'type': 'hard_stop',
            'artifact': str(artifact_path),
            'timestamp': create_run_timestamp(),
            'approved': False
        }

        # Display checkpoint message
        print(f"\n{'='*70}")
        print(f"CHECKPOINT {cp_id.upper()}: REQUIRES APPROVAL")
        print(f"{'='*70}")
        if message:
            print(f"\n{message}\n")
        print(f"Artifact: {artifact_path}")
        print(f"\nPlease review the artifact and re-run with:")
        print(f"  --checkpoint-approve {cp_id}")
        print(f"\nOr approve all checkpoints with:")
        print(f"  --checkpoint-approve-all")
        print(f"{'='*70}\n")

        # Exit
        sys.exit(0)

    def soft_pause(self, cp_id: str, artifact_path: Path, message: str = "",
                   auto_proceed_seconds: int = 5) -> None:
        """
        Soft-pause checkpoint - auto-proceeds unless user requested review.

        Args:
            cp_id: Checkpoint ID (e.g., 'cp2', 'cp3')
            artifact_path: Path to checkpoint artifact for review
            message: Additional context message
            auto_proceed_seconds: Seconds to wait before auto-proceeding
        """
        # Check if user requested review
        if cp_id in self.approved_checkpoints:
            logging.info(f"Checkpoint {cp_id} review requested, pausing...")
            self.hard_stop(cp_id, artifact_path, message)
            return

        # Save checkpoint state
        self.checkpoint_states[cp_id] = {
            'type': 'soft_pause',
            'artifact': str(artifact_path),
            'timestamp': create_run_timestamp(),
            'auto_proceeded': True
        }

        # Display checkpoint message
        print(f"\n{'-'*70}")
        print(f"CHECKPOINT {cp_id.upper()}: AUTO-PROCEEDING IN {auto_proceed_seconds}s")
        print(f"{'-'*70}")
        if message:
            print(f"\n{message}\n")
        print(f"Artifact: {artifact_path}")
        print(f"\nTo review this checkpoint next time, run with:")
        print(f"  --checkpoint-review {cp_id}")
        print(f"{'-'*70}\n")

        # Wait
        time.sleep(auto_proceed_seconds)
        logging.info(f"Auto-proceeding past checkpoint {cp_id}")

    def save_checkpoint_log(self, output_dir: Path) -> None:
        """Save checkpoint log to file."""
        log_path = output_dir / 'checkpoint_log.json'
        with open(log_path, 'w') as f:
            json.dump(self.checkpoint_states, f, indent=2)
        logging.info(f"Checkpoint log saved to {log_path}")


class ModelOrchestrator:
    """Main orchestrator for three-statement model."""

    def __init__(self, config: Dict[str, Any], output_dir: Path,
                 checkpoint_manager: CheckpointManager):
        """
        Initialize orchestrator.

        Args:
            config: Merged configuration dictionary
            output_dir: Output directory for all artifacts
            checkpoint_manager: Checkpoint manager instance
        """
        self.config = config
        self.output_dir = Path(output_dir)
        self.output_dir.mkdir(parents=True, exist_ok=True)
        self.checkpoint_manager = checkpoint_manager
        self.run_manifest = {
            'version': '1.0.0',
            'timestamp': create_run_timestamp(),
            'skill_version': '0.1.0',
            'inputs': {},
            'schemas': {},
            'defaults_applied': {},
            'integrity_checks': {},
            'environment': {},
            'outputs': {},
            'random_seeds': config.get('random_seeds', {})
        }

    def setup_logging(self) -> None:
        """Configure logging based on config."""
        log_config = self.config.get('logging', {})
        log_level = getattr(logging, log_config.get('level', 'INFO'))

        logging.basicConfig(
            level=log_level,
            format='%(asctime)s - %(name)s - %(levelname)s - %(message)s',
            handlers=[
                logging.StreamHandler(sys.stdout)
            ]
        )

        if log_config.get('write_to_file', True):
            log_file = self.output_dir / log_config.get('log_file', 'model_run.log')
            file_handler = logging.FileHandler(log_file)
            file_handler.setFormatter(
                logging.Formatter('%(asctime)s - %(name)s - %(levelname)s - %(message)s')
            )
            logging.getLogger().addHandler(file_handler)

    def stage1_extract(self, ticker: str) -> None:
        """Run Stage 1: Statement Extraction & Standardization."""
        logging.info("="*70)
        logging.info("STAGE 1: Statement Extraction & Standardization")
        logging.info("="*70)

        from stage1_extract import extract_and_standardize

        # Run extraction
        result = extract_and_standardize(
            ticker=ticker,
            config=self.config,
            output_dir=self.output_dir
        )

        # Update manifest
        self.run_manifest['inputs'].update(result['manifest_inputs'])

        # Checkpoint 1: Hard-Stop - Mapping Confirmation
        cp1_artifact = self.output_dir / 'checkpoints' / 'cp1_mapping' / 'mapping_review.md'
        cp1_message = f"""
Stage 1 complete. Please review:
- Unmapped Compustat items
- LLM-extracted flags from MD&A
- Any restatements or data anomalies

File: {cp1_artifact}
"""
        self.checkpoint_manager.hard_stop('cp1', cp1_artifact, cp1_message)

    def stage2_schedules(self) -> None:
        """Run Stage 2: Supporting Schedules."""
        logging.info("="*70)
        logging.info("STAGE 2: Supporting Schedules")
        logging.info("="*70)

        from stage2_schedules import build_schedules

        # Run schedule builder
        result = build_schedules(
            statements_dir=self.output_dir,
            config=self.config,
            output_dir=self.output_dir
        )

        # Checkpoint 2: Soft-Pause - Schedules Summary
        cp2_artifact = self.output_dir / 'checkpoints' / 'cp2_schedules' / 'schedules_diff.md'
        cp2_message = f"""
Stage 2 complete. Summary:
- {result['schedules_built']} schedules built
- {result['warnings']} warnings
- See detailed notes in artifact

File: {cp2_artifact}
"""
        auto_proceed = self.config.get('checkpoints', {}).get('cp2_schedules', {}).get('auto_proceed_seconds', 5)
        self.checkpoint_manager.soft_pause('cp2', cp2_artifact, cp2_message, auto_proceed)

    def stage3_integrity(self) -> None:
        """Run Stage 3: Historical Integrity Checks (R)."""
        logging.info("="*70)
        logging.info("STAGE 3: Historical Integrity Checks")
        logging.info("="*70)

        import subprocess

        # Call R script
        r_script = Path(__file__).parent / 'src' / 'r' / 'stage3_integrity.R'
        cmd = [
            'Rscript',
            str(r_script),
            '--input-dir', str(self.output_dir),
            '--config', str(self.output_dir / 'config.yaml')
        ]

        logging.info(f"Running: {' '.join(cmd)}")
        result = subprocess.run(cmd, capture_output=True, text=True)

        if result.returncode != 0:
            logging.error(f"Stage 3 failed with exit code {result.returncode}")
            logging.error(f"stdout: {result.stdout}")
            logging.error(f"stderr: {result.stderr}")
            sys.exit(1)

        logging.info(result.stdout)

        # Check for integrity failures
        integrity_log = self.output_dir / 'integrity_log.csv'
        if integrity_log.exists():
            import pandas as pd
            log_df = pd.read_csv(integrity_log)

            halts = log_df[log_df['severity'] == 'halt']
            fails = halts[~halts['passed']]

            if len(fails) > 0:
                # Hard failure - create checkpoint artifact and exit
                cp3_artifact = self.output_dir / 'checkpoints' / 'cp3_integrity' / 'integrity_failures.md'
                cp3_artifact.parent.mkdir(parents=True, exist_ok=True)

                with open(cp3_artifact, 'w') as f:
                    f.write("# Historical Integrity Check FAILURES\n\n")
                    f.write(f"**{len(fails)} critical checks failed. Cannot proceed to projection.**\n\n")
                    for _, row in fails.iterrows():
                        f.write(f"## {row['check']} - {row['period']}\n\n")
                        f.write(f"- Expected: {row['expected']}\n")
                        f.write(f"- Actual: {row['actual']}\n")
                        f.write(f"- Residual: {row['residual']}\n")
                        f.write(f"- Tolerance: {row['tolerance']}\n")
                        f.write(f"- Likely Source: {row.get('likely_source', 'Unknown')}\n\n")

                logging.error(f"Integrity checks failed. See: {cp3_artifact}")
                sys.exit(1)

            # Check for warnings
            warns = log_df[log_df['severity'] == 'warn']
            warn_fails = warns[~warns['passed']]

            if len(warn_fails) > 0:
                # Soft pause for warnings
                cp3_artifact = self.output_dir / 'checkpoints' / 'cp3_integrity' / 'integrity_summary.md'
                cp3_artifact.parent.mkdir(parents=True, exist_ok=True)

                with open(cp3_artifact, 'w') as f:
                    f.write("# Historical Integrity Check Summary\n\n")
                    f.write(f"**{len(warn_fails)} non-critical checks had warnings.**\n\n")
                    for _, row in warn_fails.iterrows():
                        f.write(f"## {row['check']} - {row['period']}\n\n")
                        f.write(f"- Expected: {row['expected']}\n")
                        f.write(f"- Actual: {row['actual']}\n")
                        f.write(f"- Residual: {row['residual']}\n")
                        f.write(f"- Tolerance: {row['tolerance']}\n\n")

                cp3_message = f"Stage 3 complete. {len(warn_fails)} warnings (non-critical)."
                auto_proceed = self.config.get('checkpoints', {}).get('cp3_integrity', {}).get('auto_proceed_seconds', 5)
                self.checkpoint_manager.soft_pause('cp3', cp3_artifact, cp3_message, auto_proceed)

        logging.info("Stage 3 complete: All integrity checks passed")

    def stage4_assumptions(self) -> None:
        """Run Stage 4: Projection Assumptions (R)."""
        logging.info("="*70)
        logging.info("STAGE 4: Projection Assumptions")
        logging.info("="*70)

        import subprocess

        # Call R script
        r_script = Path(__file__).parent / 'src' / 'r' / 'stage4_assumptions.R'
        cmd = [
            'Rscript',
            str(r_script),
            '--input-dir', str(self.output_dir),
            '--config', str(self.output_dir / 'config.yaml')
        ]

        logging.info(f"Running: {' '.join(cmd)}")
        result = subprocess.run(cmd, capture_output=True, text=True)

        if result.returncode != 0:
            logging.error(f"Stage 4 failed with exit code {result.returncode}")
            logging.error(f"stdout: {result.stdout}")
            logging.error(f"stderr: {result.stderr}")
            sys.exit(1)

        logging.info(result.stdout)

        # Checkpoint 4: Hard-Stop - Assumption Sign-Off
        cp4_artifact = self.output_dir / 'checkpoints' / 'cp4_assumptions' / 'assumption_sheet.csv'
        cp4_message = f"""
Stage 4 complete. Please review:
- Projection methods for each line item
- Auto-generated parameters
- Flags for high variance or unusual patterns

You may edit the CSV directly before approving.

File: {cp4_artifact}
"""
        self.checkpoint_manager.hard_stop('cp4', cp4_artifact, cp4_message)

    def stage5_project_value(self) -> None:
        """Run Stage 5: Project, Value, Stress-Test (R)."""
        logging.info("="*70)
        logging.info("STAGE 5: Project, Value, Stress-Test")
        logging.info("="*70)

        import subprocess

        # Call R script
        r_script = Path(__file__).parent / 'src' / 'r' / 'stage5_project.R'
        cmd = [
            'Rscript',
            str(r_script),
            '--input-dir', str(self.output_dir),
            '--config', str(self.output_dir / 'config.yaml')
        ]

        logging.info(f"Running: {' '.join(cmd)}")
        result = subprocess.run(cmd, capture_output=True, text=True)

        if result.returncode != 0:
            logging.error(f"Stage 5 failed with exit code {result.returncode}")
            logging.error(f"stdout: {result.stdout}")
            logging.error(f"stderr: {result.stderr}")
            sys.exit(1)

        logging.info(result.stdout)
        logging.info("Stage 5 complete: Projection and valuation finished")

    def stage6_report(self, ticker: str) -> None:
        """Run Stage 6: Generate Quarto Report."""
        logging.info("="*70)
        logging.info("STAGE 6: Generate Report")
        logging.info("="*70)

        import subprocess

        # Render Quarto report
        qmd_template = Path(__file__).parent / 'src' / 'quarto' / 'report_template.qmd'
        output_format = self.config.get('output', {}).get('report_format', 'pdf')

        # Copy template to output dir with parameters
        output_qmd = self.output_dir / 'report.qmd'

        # Read template and add parameters
        with open(qmd_template, 'r') as f:
            template_content = f.read()

        # Replace placeholders
        template_content = template_content.replace('{Ticker}', ticker)

        with open(output_qmd, 'w') as f:
            f.write(template_content)

        # Render
        cmd = [
            'quarto',
            'render',
            str(output_qmd),
            '--to', output_format
        ]

        logging.info(f"Running: {' '.join(cmd)}")
        result = subprocess.run(cmd, capture_output=True, text=True, cwd=self.output_dir)

        if result.returncode != 0:
            logging.error(f"Stage 6 failed with exit code {result.returncode}")
            logging.error(f"stdout: {result.stdout}")
            logging.error(f"stderr: {result.stderr}")
            logging.warning("Quarto rendering failed. Manual review may be needed.")
            # Don't exit - allow user to review intermediate outputs
        else:
            logging.info(result.stdout)
            output_file = self.output_dir / f'report.{output_format}'
            final_file = self.output_dir / f'{ticker}_financial_model.{output_format}'
            if output_file.exists():
                output_file.rename(final_file)
                logging.info(f"Report generated: {final_file}")

    def save_manifest(self) -> None:
        """Save run manifest to JSON."""
        manifest_path = self.output_dir / 'run_manifest.json'
        with open(manifest_path, 'w') as f:
            json.dump(self.run_manifest, f, indent=2)
        logging.info(f"Run manifest saved to {manifest_path}")

    def run(self, ticker: str) -> None:
        """Run full model orchestration."""
        self.setup_logging()
        logging.info(f"Starting three-statement model for {ticker}")
        logging.info(f"Output directory: {self.output_dir}")

        try:
            # Stage 1: Extract
            self.stage1_extract(ticker)

            # Stage 2: Schedules
            self.stage2_schedules()

            # Stage 3: Integrity
            self.stage3_integrity()

            # Stage 4: Assumptions
            self.stage4_assumptions()

            # Stage 5: Project & Value
            self.stage5_project_value()

            # Stage 6: Report
            self.stage6_report(ticker)

            # Save manifest
            self.save_manifest()

            # Save checkpoint log
            self.checkpoint_manager.save_checkpoint_log(self.output_dir)

            logging.info("="*70)
            logging.info("MODEL COMPLETE")
            logging.info("="*70)
            logging.info(f"All outputs saved to: {self.output_dir}")

        except Exception as e:
            logging.error(f"Model failed with error: {e}", exc_info=True)
            sys.exit(1)


def main():
    """Main entry point."""
    parser = argparse.ArgumentParser(
        description='Three-Statement Financial Model Generator',
        formatter_class=argparse.RawDescriptionHelpFormatter
    )

    parser.add_argument('ticker', help='Stock ticker symbol (e.g., SM, PAAS)')
    parser.add_argument('-c', '--config', help='Path to user config YAML file')
    parser.add_argument('-o', '--output-dir', default='./output',
                       help='Output directory (default: ./output)')
    parser.add_argument('--checkpoint-approve', action='append', default=[],
                       help='Approve specific checkpoint (e.g., cp1, cp4)')
    parser.add_argument('--checkpoint-approve-all', action='store_true',
                       help='Auto-approve all hard-stop checkpoints')
    parser.add_argument('--checkpoint-review', action='append', default=[],
                       help='Request review of soft-pause checkpoint (e.g., cp2, cp3)')

    args = parser.parse_args()

    # Load default config
    default_config_path = Path(__file__).parent / 'config' / 'defaults.yaml'
    default_config = load_config(str(default_config_path))

    # Load user config if provided
    user_config = None
    if args.config:
        user_config = load_config(args.config)

    # Merge configs
    config = merge_configs(default_config, user_config)

    # Prepare approved checkpoints
    approved = set(args.checkpoint_approve)
    if args.checkpoint_approve_all:
        approved.update(['cp1', 'cp4'])

    # Treat checkpoint-review as approved (to trigger the pause)
    approved.update(args.checkpoint_review)

    # Create output directory
    output_dir = Path(args.output_dir) / args.ticker / datetime.now().strftime('%Y%m%d_%H%M%S')
    output_dir.mkdir(parents=True, exist_ok=True)

    # Save merged config to output dir
    config_out_path = output_dir / 'config.yaml'
    with open(config_out_path, 'w') as f:
        yaml.dump(config, f, default_flow_style=False)

    # Create checkpoint manager
    checkpoint_dir = output_dir / 'checkpoints'
    checkpoint_manager = CheckpointManager(checkpoint_dir, list(approved))

    # Create orchestrator
    orchestrator = ModelOrchestrator(config, output_dir, checkpoint_manager)

    # Run
    orchestrator.run(args.ticker)


if __name__ == '__main__':
    main()
