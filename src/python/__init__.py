"""
Three-Statement Financial Model Skill
Python package initialization
"""

__version__ = '0.1.0'
__author__ = 'Financial Modeling Fall 2026'

from .utils import (
    compute_sha256,
    normalize_line_item_name,
    parse_period,
    format_period,
    safe_divide,
    calculate_cagr,
    format_currency,
    format_percentage
)

from .parquet_writer import (
    ParquetWriter,
    write_statements_parquet,
    write_schedules_parquet,
    read_statements_parquet,
    read_schedules_parquet
)

__all__ = [
    'compute_sha256',
    'normalize_line_item_name',
    'parse_period',
    'format_period',
    'safe_divide',
    'calculate_cagr',
    'format_currency',
    'format_percentage',
    'ParquetWriter',
    'write_statements_parquet',
    'write_schedules_parquet',
    'read_statements_parquet',
    'read_schedules_parquet',
]
