# R Helper Functions for Three-Statement Model
# Shared utilities for R scripts

library(arrow)
library(data.table)
library(yaml)

#' Read statements Parquet file with schema validation
#'
#' @param file_path Path to Parquet file
#' @param validate Whether to validate schema
#' @return data.table with statements
read_statements <- function(file_path, validate = TRUE) {
  cat("Reading statements from:", file_path, "\n")

  if (!file.exists(file_path)) {
    stop(paste("File not found:", file_path))
  }

  # Read Parquet
  df <- arrow::read_parquet(file_path, as_data_frame = TRUE)

  # Convert to data.table for performance
  dt <- as.data.table(df)

  # Validate required columns
  if (validate) {
    required_cols <- c(
      'period', 'period_date', 'period_type', 'fiscal_year',
      'statement', 'line_item', 'value', 'source'
    )

    missing_cols <- setdiff(required_cols, names(dt))
    if (length(missing_cols) > 0) {
      stop(paste("Missing required columns:", paste(missing_cols, collapse = ", ")))
    }
  }

  # Convert date column
  if ('period_date' %in% names(dt)) {
    dt[, period_date := as.Date(period_date)]
  }

  cat("Loaded", nrow(dt), "rows\n")
  return(dt)
}

#' Read schedules Parquet file
#'
#' @param file_path Path to Parquet file
#' @return data.table with schedules
read_schedules <- function(file_path) {
  cat("Reading schedules from:", file_path, "\n")

  if (!file.exists(file_path)) {
    warning(paste("Schedule file not found:", file_path))
    return(data.table())
  }

  df <- arrow::read_parquet(file_path, as_data_frame = TRUE)
  dt <- as.data.table(df)

  if ('period_date' %in% names(dt)) {
    dt[, period_date := as.Date(period_date)]
  }

  cat("Loaded", nrow(dt), "rows\n")
  return(dt)
}

#' Get value for specific line item in period
#'
#' @param dt data.table with statements
#' @param statement Statement type
#' @param line_item Line item name
#' @param period Period string
#' @return Numeric value or NA
get_line_item <- function(dt, statement, line_item, period) {
  row <- dt[statement == ..statement & line_item == ..line_item & period == ..period]

  if (nrow(row) == 0) {
    return(NA_real_)
  }

  return(row$value[1])
}

#' Get time series for specific line item
#'
#' @param dt data.table with statements
#' @param statement Statement type
#' @param line_item Line item name
#' @return Named vector with periods as names
get_line_item_series <- function(dt, statement, line_item) {
  subset <- dt[statement == ..statement & line_item == ..line_item]
  subset <- subset[order(period_date)]

  values <- subset$value
  names(values) <- subset$period

  return(values)
}

#' Calculate tolerance (max of absolute or relative)
#'
#' @param base_value Base value for relative tolerance
#' @param tolerance_abs Absolute tolerance
#' @param tolerance_rel Relative tolerance (as decimal)
#' @param mode 'absolute', 'relative', or 'max'
#' @return Tolerance value
calculate_tolerance <- function(base_value, tolerance_abs, tolerance_rel, mode = 'max') {
  abs_val <- abs(base_value)

  if (mode == 'absolute') {
    return(tolerance_abs)
  } else if (mode == 'relative') {
    return(abs_val * tolerance_rel)
  } else if (mode == 'max') {
    return(max(tolerance_abs, abs_val * tolerance_rel))
  } else {
    stop(paste("Unknown tolerance mode:", mode))
  }
}

#' Create integrity check result
#'
#' @param check Check name
#' @param period Period string
#' @param passed Whether check passed
#' @param expected Expected value
#' @param actual Actual value
#' @param residual Difference
#' @param tolerance Tolerance used
#' @param severity 'halt' or 'warn'
#' @param likely_source Likely source of discrepancy
#' @return List with check result
create_check_result <- function(check, period, passed, expected, actual,
                               residual, tolerance, severity,
                               likely_source = NA_character_) {
  list(
    check = check,
    period = period,
    passed = passed,
    expected = expected,
    actual = actual,
    residual = residual,
    tolerance = tolerance,
    severity = severity,
    likely_source = likely_source
  )
}

#' Safe division (returns 0 if denominator is 0)
#'
#' @param numerator Numerator
#' @param denominator Denominator
#' @param default Default value if denominator is 0
#' @return Result of division
safe_divide <- function(numerator, denominator, default = 0) {
  ifelse(abs(denominator) < 1e-9, default, numerator / denominator)
}

#' Load configuration YAML
#'
#' @param config_path Path to config file
#' @return List with configuration
load_config <- function(config_path) {
  if (!file.exists(config_path)) {
    stop(paste("Config file not found:", config_path))
  }

  config <- yaml::read_yaml(config_path)
  return(config)
}

#' Format currency
#'
#' @param value Numeric value
#' @param decimals Number of decimal places
#' @return Formatted string
format_currency <- function(value, decimals = 0) {
  if (is.na(value)) return("N/A")

  abs_val <- abs(value)
  sign <- ifelse(value < 0, "-", "")

  if (abs_val >= 1e9) {
    return(paste0(sign, "$", format(round(abs_val / 1e9, decimals), nsmall = decimals), "B"))
  } else if (abs_val >= 1e6) {
    return(paste0(sign, "$", format(round(abs_val / 1e6, decimals), nsmall = decimals), "M"))
  } else if (abs_val >= 1e3) {
    return(paste0(sign, "$", format(round(abs_val / 1e3, decimals), nsmall = decimals), "K"))
  } else {
    return(paste0(sign, "$", format(round(abs_val, decimals), nsmall = decimals)))
  }
}

#' Format percentage
#'
#' @param value Decimal value (e.g., 0.05 for 5%)
#' @param decimals Number of decimal places
#' @return Formatted string
format_percentage <- function(value, decimals = 1) {
  if (is.na(value)) return("N/A")
  return(paste0(format(round(value * 100, decimals), nsmall = decimals), "%"))
}

#' Write data.table to Parquet with CSV mirror
#'
#' @param dt data.table to write
#' @param output_path Path for output (without extension)
#' @param write_csv Whether to also write CSV
write_table <- function(dt, output_path, write_csv = TRUE) {
  # Write Parquet
  parquet_path <- paste0(output_path, ".parquet")
  arrow::write_parquet(dt, parquet_path, compression = "snappy")
  cat("Written:", parquet_path, "\n")

  # Write CSV
  if (write_csv) {
    csv_path <- paste0(output_path, ".csv")
    fwrite(dt, csv_path)
    cat("Written:", csv_path, "\n")
  }
}

#' Get unique periods from statements
#'
#' @param dt data.table with statements
#' @return Character vector of unique periods (sorted)
get_periods <- function(dt) {
  periods <- unique(dt[, .(period, period_date)])[order(period_date)]$period
  return(periods)
}

#' Check if line item exists
#'
#' @param dt data.table with statements
#' @param statement Statement type
#' @param line_item Line item name
#' @return Logical
has_line_item <- function(dt, statement, line_item) {
  nrow(dt[statement == ..statement & line_item == ..line_item]) > 0
}

#' Print section header
#'
#' @param text Header text
print_header <- function(text) {
  cat("\n")
  cat(strrep("=", 70), "\n")
  cat(text, "\n")
  cat(strrep("=", 70), "\n")
}

#' Print subsection header
#'
#' @param text Header text
print_subheader <- function(text) {
  cat("\n")
  cat(strrep("-", 70), "\n")
  cat(text, "\n")
  cat(strrep("-", 70), "\n")
}
