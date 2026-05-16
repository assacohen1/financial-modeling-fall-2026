"""
Stage 1: Statement Extraction & Standardization
Main orchestrator for extracting and standardizing financial data.
"""

import logging
import json
from pathlib import Path
from typing import Dict, List, Optional, Any
import pandas as pd
import yaml
from datetime import datetime

from utils import (
    compute_sha256,
    normalize_line_item_name,
    format_period,
    load_config
)
from wrds_client import WRDSClient
from sec_api import SECClient
from llm_extraction import LLMExtractor
from period_spine import PeriodSpine, detect_fiscal_year_end_month, create_projection_periods
from parquet_writer import ParquetWriter
from schemas.parquet_schemas.statements import create_statements_row

logger = logging.getLogger(__name__)


def load_wrds_item_mapping(mapping_path: Path) -> Dict[str, Any]:
    """Load WRDS item mapping configuration."""
    with open(mapping_path, 'r') as f:
        return yaml.safe_load(f)


def map_compustat_item(item_code: str, mapping: Dict,
                      is_quarterly: bool = False) -> Optional[Dict[str, str]]:
    """
    Map Compustat item code to standardized name.

    Args:
        item_code: Compustat item code (e.g., 'revt', 'at')
        mapping: WRDS item mapping dictionary
        is_quarterly: Whether this is quarterly data

    Returns:
        Dictionary with name, statement, description or None
    """
    # Check quarterly suffixes first
    if is_quarterly and item_code in mapping.get('quarterly_suffixes', {}):
        name = mapping['quarterly_suffixes'][item_code]
        return {
            'name': name,
            'statement': 'unknown',  # Will be inferred
            'description': f'{name} (quarterly)'
        }

    # Check each statement section
    for section_name, items in mapping.items():
        if section_name.startswith('balance_sheet'):
            statement = 'balance_sheet'
        elif section_name == 'income_statement':
            statement = 'income_statement'
        elif section_name == 'cash_flow_statement':
            statement = 'cash_flow'
        elif section_name == 'metadata':
            continue  # Skip metadata items
        else:
            continue

        if item_code in items:
            item_info = items[item_code]
            return {
                'name': item_info['name'],
                'statement': statement,
                'description': item_info.get('description', '')
            }

    return None


def extract_and_standardize(ticker: str, config: Dict[str, Any],
                            output_dir: Path) -> Dict[str, Any]:
    """
    Main extraction and standardization function.

    Args:
        ticker: Stock ticker symbol
        config: Configuration dictionary
        output_dir: Output directory for files

    Returns:
        Dictionary with extraction results and manifest inputs
    """
    logger.info(f"Starting Stage 1: Extraction for {ticker}")

    output_dir = Path(output_dir)
    output_dir.mkdir(parents=True, exist_ok=True)

    # Load WRDS mapping
    mapping_path = Path(__file__).parent.parent.parent / 'config' / 'wrds_item_mapping.yaml'
    wrds_mapping = load_wrds_item_mapping(mapping_path)

    # Initialize clients
    try:
        wrds_client = WRDSClient()
    except Exception as e:
        logger.error(f"Failed to initialize WRDS client: {e}")
        raise

    sec_client = SECClient()
    llm_extractor = LLMExtractor()

    # Initialize Parquet writer
    parquet_writer = ParquetWriter(output_dir)

    # Track unmapped items and notes
    unmapped_items = []
    notes = []

    try:
        # Step 1: Get company info
        logger.info("Fetching company information...")
        company_info = wrds_client.get_company_info(ticker)

        # Save metadata
        metadata = {
            'ticker': ticker,
            'company_name': company_info.get('company_name'),
            'cik': company_info.get('cik'),
            'sic': company_info.get('sic'),
            'fiscal_year_end_month': company_info.get('fiscal_year_end'),
            'extraction_timestamp': datetime.utcnow().isoformat() + 'Z'
        }

        metadata_path = output_dir / 'metadata.json'
        with open(metadata_path, 'w') as f:
            json.dump(metadata, f, indent=2)

        logger.info(f"Company: {company_info['company_name']}")
        logger.info(f"CIK: {company_info['cik']}, SIC: {company_info['sic']}")

        # Step 2: Get historical data from WRDS
        logger.info("Fetching historical financial data from WRDS...")

        data_config = config.get('data', {})
        historical_years = data_config.get('historical_years', 5)

        # Calculate year range
        current_year = datetime.now().year
        start_year = current_year - historical_years

        annual_df = wrds_client.get_fundamentals_annual(
            ticker,
            start_year=start_year,
            end_year=current_year
        )

        # Compute SHA-256 of raw data
        data_sha256 = compute_sha256(annual_df)
        logger.info(f"Data SHA-256: {data_sha256}")

        # Step 3: Build period spine
        logger.info("Building period spine...")

        fiscal_year_end = company_info.get('fiscal_year_end')
        if not fiscal_year_end:
            # Detect from dates
            fiscal_year_end = detect_fiscal_year_end_month(
                pd.to_datetime(annual_df['datadate']).dt.date.tolist()
            )

        period_spine = PeriodSpine(fiscal_year_end)
        period_spine.from_dataframe(
            annual_df,
            period_date_col='datadate',
            fiscal_year_col='fyear'
        )

        # Save period spine
        period_spine_path = output_dir / 'period_spine.json'
        with open(period_spine_path, 'w') as f:
            json.dump(period_spine.to_dict(), f, indent=2)

        # Step 4: Standardize line items
        logger.info("Standardizing line items...")

        statements_rows = []

        for _, row in annual_df.iterrows():
            period_date = pd.to_datetime(row['datadate']).date()
            fiscal_year = int(row['fyear'])
            period = format_period(period_date, 'annual')

            # Process each column (Compustat item)
            for col in annual_df.columns:
                # Skip metadata columns
                if col in ['gvkey', 'datadate', 'fyear', 'fyr']:
                    continue

                value = row[col]

                # Skip null values
                if pd.isna(value):
                    continue

                # Map item
                item_info = map_compustat_item(col, wrds_mapping)

                if item_info:
                    # Successfully mapped
                    statements_rows.append(create_statements_row(
                        period=period,
                        period_date=period_date,
                        period_type='annual',
                        fiscal_year=fiscal_year,
                        fiscal_quarter=None,
                        statement=item_info['statement'],
                        line_item=item_info['name'],
                        value=float(value),
                        source='wrds_compustat',
                        data_item_code=col,
                        is_projected=False,
                        sha256_source=data_sha256
                    ))
                else:
                    # Unmapped item
                    unmapped_items.append({
                        'compustat_code': col,
                        'sample_value': float(value),
                        'periods_present': 1
                    })

                    # Create with normalized name
                    normalized_name = normalize_line_item_name(col)

                    statements_rows.append(create_statements_row(
                        period=period,
                        period_date=period_date,
                        period_type='annual',
                        fiscal_year=fiscal_year,
                        fiscal_quarter=None,
                        statement='unknown',
                        line_item=normalized_name,
                        value=float(value),
                        source='wrds_unmapped',
                        data_item_code=col,
                        is_projected=False,
                        sha256_source=data_sha256
                    ))

        # Create statements DataFrame
        statements_df = pd.DataFrame(statements_rows)

        logger.info(f"Standardized {len(statements_df)} line items across {len(annual_df)} periods")

        # Step 5: Extract MD&A flags (if LLM available)
        llm_flags = []

        if company_info.get('cik'):
            logger.info("Extracting MD&A section from latest 10-K...")

            try:
                md_and_a_text = sec_client.get_latest_10k_md_and_a(company_info['cik'])

                if md_and_a_text:
                    logger.info("Extracting flags from MD&A using LLM...")
                    latest_fy = annual_df['fyear'].max()

                    extraction_result = llm_extractor.extract_md_and_a_flags(
                        md_and_a_text,
                        ticker,
                        latest_fy
                    )

                    llm_flags = extraction_result.get('one_time_items', [])
                    logger.info(f"Extracted {len(llm_flags)} flags from MD&A")

                    # Save full extraction result
                    llm_path = output_dir / 'md_and_a_extraction.json'
                    with open(llm_path, 'w') as f:
                        json.dump(extraction_result, f, indent=2)

            except Exception as e:
                logger.warning(f"Failed to extract MD&A flags: {e}")
                notes.append(f"MD&A extraction failed: {str(e)}")

        # Step 6: Write outputs
        logger.info("Writing outputs...")

        # Write statements Parquet + CSV
        parquet_writer.write_statements(
            statements_df,
            'statements_historical',
            write_csv=True
        )

        # Consolidate unmapped items
        unmapped_consolidated = {}
        for item in unmapped_items:
            code = item['compustat_code']
            if code not in unmapped_consolidated:
                unmapped_consolidated[code] = item
            else:
                unmapped_consolidated[code]['periods_present'] += 1

        unmapped_list = sorted(
            unmapped_consolidated.values(),
            key=lambda x: x['periods_present'],
            reverse=True
        )

        # Step 7: Create CP1 checkpoint artifact
        logger.info("Creating CP1 checkpoint artifact...")

        cp1_dir = output_dir / 'checkpoints' / 'cp1_mapping'
        cp1_dir.mkdir(parents=True, exist_ok=True)

        cp1_artifact = cp1_dir / 'mapping_review.md'

        with open(cp1_artifact, 'w') as f:
            f.write("# Stage 1: Mapping Confirmation (CP1)\n\n")
            f.write(f"**Company**: {company_info['company_name']} ({ticker})\n")
            f.write(f"**CIK**: {company_info['cik']}, **SIC**: {company_info['sic']}\n")
            f.write(f"**Periods Retrieved**: {len(annual_df)} years\n")
            f.write(f"**Data SHA-256**: `{data_sha256}`\n\n")

            f.write("---\n\n")

            # Unmapped items
            f.write("## Unmapped Compustat Items\n\n")

            if unmapped_list:
                f.write(f"**{len(unmapped_list)} items could not be mapped** to standardized names.\n\n")
                f.write("| Compustat Code | Sample Value | Periods Present |\n")
                f.write("|----------------|--------------|----------------|\n")

                for item in unmapped_list[:20]:  # Show top 20
                    f.write(f"| {item['compustat_code']} | {item['sample_value']:,.0f} | {item['periods_present']} |\n")

                if len(unmapped_list) > 20:
                    f.write(f"\n*...and {len(unmapped_list) - 20} more*\n")

                f.write("\n**Action Required**: Review unmapped items. Add to `config/wrds_item_mapping.yaml` if needed.\n\n")
            else:
                f.write("✅ All items successfully mapped.\n\n")

            # LLM-extracted flags
            f.write("## LLM-Extracted Flags from MD&A\n\n")

            if llm_flags:
                f.write(f"**{len(llm_flags)} flags extracted** from latest 10-K MD&A:\n\n")

                for flag in llm_flags:
                    f.write(f"### {flag['type'].replace('_', ' ').title()}\n\n")
                    f.write(f"- **Description**: {flag['description']}\n")

                    if flag.get('amount'):
                        f.write(f"- **Amount**: ${flag['amount']:,.0f}\n")

                    if flag.get('period'):
                        f.write(f"- **Period**: {flag['period']}\n")

                    f.write(f"- **Confidence**: {flag['confidence']}\n")

                    if flag.get('quote'):
                        f.write(f"- **Quote**: \"{flag['quote'][:200]}...\"\n")

                    f.write("\n")

                f.write("\n**Action Required**: Review flags for accuracy. These will be used for modeling adjustments.\n\n")
            else:
                f.write("ℹ️ No flags extracted (MD&A not available or LLM not configured).\n\n")

            # Additional notes
            if notes:
                f.write("## Notes & Warnings\n\n")
                for note in notes:
                    f.write(f"- {note}\n")
                f.write("\n")

            f.write("---\n\n")
            f.write("**Next Steps**: Approve this checkpoint to proceed to Stage 2 (Schedules)\n\n")
            f.write("```bash\n")
            f.write(f"python orchestrator.py {ticker} --checkpoint-approve cp1\n")
            f.write("```\n")

        logger.info(f"CP1 artifact created: {cp1_artifact}")

        # Return manifest inputs
        manifest_inputs = {
            'ticker': ticker,
            'data_source': 'wrds_compustat',
            'query_params': {
                'dataset': 'funda',
                'start_year': start_year,
                'end_year': current_year
            },
            'query_result_sha256': data_sha256,
            'periods_retrieved': len(annual_df),
            'unmapped_items': len(unmapped_list),
            'llm_flags_extracted': len(llm_flags)
        }

        return {
            'manifest_inputs': manifest_inputs,
            'statements_df': statements_df,
            'period_spine': period_spine,
            'metadata': metadata
        }

    finally:
        # Close WRDS connection
        wrds_client.close()
