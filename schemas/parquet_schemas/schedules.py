"""
PyArrow schemas for typed Parquet I/O of supporting schedules.
"""

import pyarrow as pa

# Schema for supporting schedules
# More flexible structure to accommodate different schedule types
SCHEDULES_SCHEMA = pa.schema([
    ('schedule_name', pa.string()),    # e.g., 'working_capital', 'debt', 'ppe'
    ('period', pa.string()),           # Format: 'FY-2024-12-31'
    ('period_date', pa.date32()),      # Date object
    ('period_type', pa.string()),      # 'annual' or 'quarterly'
    ('fiscal_year', pa.int32()),       # Fiscal year
    ('fiscal_quarter', pa.int8()),     # 1-4 for quarterly, null for annual
    ('item_name', pa.string()),        # Schedule-specific item (e.g., 'dso', 'debt_tranche_1')
    ('item_category', pa.string()),    # Optional grouping (e.g., 'current_assets', 'long_term_debt')
    ('value', pa.float64()),           # Value in reporting currency
    ('units', pa.string()),            # 'currency', 'days', 'rate', 'shares', etc.
    ('is_projected', pa.bool_()),      # False for historical, True for projected
    ('calculation_note', pa.string()), # Optional note on how value was derived
])

SCHEDULES_METADATA = {
    b'version': b'1.0.0',
    b'schema_name': b'schedules',
    b'description': b'Supporting schedules for three-statement model',
}

SCHEDULES_SCHEMA_WITH_METADATA = SCHEDULES_SCHEMA.with_metadata(SCHEDULES_METADATA)


def validate_schedules_df(df) -> bool:
    """
    Validate that a DataFrame conforms to schedules schema.

    Args:
        df: pandas DataFrame to validate

    Returns:
        True if valid

    Raises:
        ValueError if validation fails
    """
    import pandas as pd

    required_columns = [field.name for field in SCHEDULES_SCHEMA]

    # Check all required columns present
    missing = set(required_columns) - set(df.columns)
    if missing:
        raise ValueError(f"Missing required columns: {missing}")

    # Check data types
    if df['value'].dtype not in ['float64', 'float32']:
        raise ValueError("Column 'value' must be float")

    if df['is_projected'].dtype != 'bool':
        raise ValueError("Column 'is_projected' must be boolean")

    # Check valid values
    valid_period_types = {'annual', 'quarterly'}
    if not set(df['period_type'].unique()).issubset(valid_period_types):
        raise ValueError(f"Invalid period_type values. Must be in {valid_period_types}")

    valid_units = {'currency', 'days', 'rate', 'shares', 'units', 'percentage', 'ratio', 'other'}
    if not set(df['units'].unique()).issubset(valid_units):
        raise ValueError(f"Invalid units values. Must be in {valid_units}")

    return True


def create_schedules_row(schedule_name: str, period: str, period_date,
                        period_type: str, fiscal_year: int, fiscal_quarter,
                        item_name: str, value: float, units: str = 'currency',
                        item_category: str = '', is_projected: bool = False,
                        calculation_note: str = '') -> dict:
    """
    Create a single row for schedules DataFrame.

    Returns:
        Dictionary with all required fields
    """
    return {
        'schedule_name': schedule_name,
        'period': period,
        'period_date': period_date,
        'period_type': period_type,
        'fiscal_year': fiscal_year,
        'fiscal_quarter': fiscal_quarter,
        'item_name': item_name,
        'item_category': item_category,
        'value': value,
        'units': units,
        'is_projected': is_projected,
        'calculation_note': calculation_note,
    }
