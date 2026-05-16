"""
PyArrow schemas for typed Parquet I/O of financial statements.
Ensures type safety and consistency across Python/R handoff.
"""

import pyarrow as pa

# Schema for historical and projected statements
# Each row represents a single line item for a single period
STATEMENTS_SCHEMA = pa.schema([
    ('period', pa.string()),           # Format: 'FY-2024-12-31' or 'Q1-2024-03-31'
    ('period_date', pa.date32()),      # Date object for sorting/filtering
    ('period_type', pa.string()),      # 'annual' or 'quarterly'
    ('fiscal_year', pa.int32()),       # Fiscal year
    ('fiscal_quarter', pa.int8()),     # 1-4 for quarterly, null for annual
    ('statement', pa.string()),        # 'income_statement', 'balance_sheet', 'cash_flow'
    ('line_item', pa.string()),        # Standardized line item name (normalized)
    ('value', pa.float64()),           # Value in reporting currency
    ('source', pa.string()),           # 'wrds_compustat', 'sec_xbrl', 'sec_text', 'projected'
    ('data_item_code', pa.string()),   # Original source code (e.g., Compustat 'REVT')
    ('is_projected', pa.bool_()),      # False for historical, True for projected
    ('sha256_source', pa.string()),    # Hash of source data (for reproducibility)
])

# Metadata to attach to the schema
STATEMENTS_METADATA = {
    b'version': b'1.0.0',
    b'schema_name': b'statements',
    b'description': b'Financial statement line items (historical and projected)',
    b'currency': b'USD',  # Default, can be overridden per-company
}

# Create schema with metadata
STATEMENTS_SCHEMA_WITH_METADATA = STATEMENTS_SCHEMA.with_metadata(STATEMENTS_METADATA)


def validate_statements_df(df) -> bool:
    """
    Validate that a DataFrame conforms to statements schema.

    Args:
        df: pandas DataFrame to validate

    Returns:
        True if valid

    Raises:
        ValueError if validation fails
    """
    import pandas as pd

    required_columns = [field.name for field in STATEMENTS_SCHEMA]

    # Check all required columns present
    missing = set(required_columns) - set(df.columns)
    if missing:
        raise ValueError(f"Missing required columns: {missing}")

    # Check data types
    if df['period'].dtype != 'object':
        raise ValueError("Column 'period' must be string")

    if not pd.api.types.is_datetime64_any_dtype(df['period_date']):
        raise ValueError("Column 'period_date' must be datetime/date")

    if df['value'].dtype not in ['float64', 'float32']:
        raise ValueError("Column 'value' must be float")

    if df['is_projected'].dtype != 'bool':
        raise ValueError("Column 'is_projected' must be boolean")

    # Check valid values
    valid_period_types = {'annual', 'quarterly'}
    if not set(df['period_type'].unique()).issubset(valid_period_types):
        raise ValueError(f"Invalid period_type values. Must be in {valid_period_types}")

    valid_statements = {'income_statement', 'balance_sheet', 'cash_flow'}
    if not set(df['statement'].unique()).issubset(valid_statements):
        raise ValueError(f"Invalid statement values. Must be in {valid_statements}")

    return True


def create_statements_row(period: str, period_date, period_type: str,
                         fiscal_year: int, fiscal_quarter, statement: str,
                         line_item: str, value: float, source: str,
                         data_item_code: str = '', is_projected: bool = False,
                         sha256_source: str = '') -> dict:
    """
    Create a single row for statements DataFrame.

    Returns:
        Dictionary with all required fields
    """
    return {
        'period': period,
        'period_date': period_date,
        'period_type': period_type,
        'fiscal_year': fiscal_year,
        'fiscal_quarter': fiscal_quarter,
        'statement': statement,
        'line_item': line_item,
        'value': value,
        'source': source,
        'data_item_code': data_item_code,
        'is_projected': is_projected,
        'sha256_source': sha256_source,
    }
